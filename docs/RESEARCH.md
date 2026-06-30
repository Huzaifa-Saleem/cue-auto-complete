# Cue — Technical Research Notes

Condensed findings that drive Cue's design. Target: non-sandboxed,
Developer-ID-signed + notarized menu-bar app, Apple Silicon, macOS 26, Swift 6.2,
distributed outside the Mac App Store.

## Decisions at a glance

- **Capture:** Accessibility API for context + an active `CGEventTap` for the
  keystroke trigger and Tab/Esc interception. On macOS 26, Accessibility is the
  governing permission (it subsumes Input Monitoring and event-posting). Do **not**
  build an Input Method (IMK) — wrong tool for an always-on augmenter.
- **Overlay:** borderless `.nonactivatingPanel` `NSPanel`, click-through,
  `orderFrontRegardless()`, all-Spaces, level `.statusBar`, hosting SwiftUI via
  `NSHostingView`, anchored at the AX caret rect (Y-flipped) with a frame/mouse
  fallback ladder.
- **Inject:** `CGEvent.keyboardSetUnicodeString` primary (≈20-char chunks, ~3 ms
  apart, post to `.cghidEventTap`); clipboard + ⌘V fallback for long/multiline; AX
  `setSelectedText` opportunistically on native fields. Pre-check
  `IsSecureEventInputEnabled()`.
- **Cloud model:** `gpt-4.1-nano` default — lowest TTFT (~0.66 s), cheapest, no
  reasoning overhead. Streaming Chat Completions, **stateless** (`store:false`),
  `max_tokens` ~16, `stop:["\n"]`, `temperature` ~0.3, continuation-style prompt.
  Debounce keystrokes 150–300 ms. (Verify any GPT-5.x id against live docs before
  hardcoding; `gpt-4.1-nano` is the safe verifiable anchor.)
- **Local model:** Apple **FoundationModels** (`SystemLanguageModel` /
  `LanguageModelSession`, `prewarm()`, `streamResponse`) when Apple Intelligence is
  available; else MLX `Qwen2.5-0.5B-Instruct-4bit` via `mlx-swift-lm`.

## 1. Capturing typed text

**CGEventTap** (`CGEvent.tapCreate`): callback is a C function pointer (no captured
context) — pass state via `userInfo` + `Unmanaged.fromOpaque`; return
`Unmanaged.passUnretained(event)` to pass through or `nil` to swallow (active tap
only). Install: `CFMachPortCreateRunLoopSource` → `CFRunLoopAddSource(.commonModes)`
→ `CGEvent.tapEnable`. Read keycode with `getIntegerValueField(.keyboardEventKeycode)`
or chars with `keyboardGetUnicodeString`.
- **Self-disable:** catch `kCGEventTapDisabledByTimeout` / `…ByUserInput` and
  re-`tapEnable`. Keep the callback trivial — **no AX/network on the tap thread**.
- `.listenOnly` tap → triggers *Input Monitoring* prompt; `.defaultTap` (active) →
  triggers *Accessibility* prompt and can swallow events. We use **active**.

**Accessibility:** `AXUIElementCreateSystemWide()` → `kAXFocusedUIElementAttribute`
→ `kAXValueAttribute` (full text), `kAXSelectedTextRangeAttribute` (`AXValue` of
`.cfRange`), `kAXSelectedTextAttribute` (selection). Live updates via `AXObserver`
(`kAXFocusedUIElementChangedNotification`, `kAXValueChangedNotification`,
`kAXSelectedTextChangedNotification`) — observers are **per-pid**
(`AXUIElementCreateApplication(pid)`). Permission: `AXIsProcessTrusted()` /
`AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt:true])`; grant takes
effect after relaunch; **re-signing during dev invalidates it**.

**Permissions:** non-sandboxed app needs no build-time entitlement; the gate is the
runtime TCC grant bound to the **code-signing identity** (keep stable). Ship
Hardened Runtime + notarization for Gatekeeper. App Sandbox forbids the AX API and
active taps outright.

## 2. Overlay + injection

**Panel:** `styleMask = [.borderless, .nonactivatingPanel]`, `isOpaque=false`,
`backgroundColor=.clear`, `hasShadow=false`, `ignoresMouseEvents=true`,
`level=.statusBar`, `collectionBehavior=[.canJoinAllSpaces,.stationary,
.fullScreenAuxiliary,.ignoresCycle]`, `hidesOnDeactivate=false`. Show via
`orderFrontRegardless()` — never `NSApp.activate`.

**Caret rect:** focused element → `kAXSelectedTextRangeAttribute` →
`AXUIElementCopyParameterizedAttributeValue(_, kAXBoundsForRangeParameterizedAttribute,
rangeValue, &bounds)` → `AXValueGetValue(_, .cgRect, &rect)`. Gotchas: 0-length range
can return `kAXErrorNoValue` — query bounds for a 1-char range at `{location-1,1}`
and anchor at its trailing edge. **Y-flip:** `appKitY = primaryScreenMaxY -
axRect.maxY`. Fallback ladder: caret rect → element frame (`kAXPositionAttribute` +
`kAXSizeAttribute`) → mouse location → window corner. (Ref: `Aeastr/CursorBounds`.)

**Injection matrix:**

| Method | Native | Electron | Browser | Terminal |
|---|---|---|---|---|
| CGEvent Unicode synth | ✅ | ✅ (tune delay) | ✅ | ✅ unless Secure Entry |
| AX setSelectedText | ✅ | ❌ no-op | ❌ | ❌ |
| Pasteboard + ⌘V | ✅ | ✅ | ✅ | ✅ if ⌘V=paste |

Use `kAXSelectedTextAttribute` (not `kAXValueAttribute`) for AX insert. For
pasteboard fallback, save/restore **all** representations, respect
`org.nspasteboard.TransientType`/`ConcealedType`, add ~300 ms delays.

## 3. App coverage (AX text availability)

- **Reliable:** native Cocoa (TextEdit, Mail, Notes, Messages, Xcode), WebKit/Safari.
- **Partial:** Chromium browsers (need AX turned on), SwiftUI/Catalyst.
- **Poor/broken caret:** Electron (Slack, VS Code, Discord, Notion, Obsidian) — AX
  tree is lazy/empty until a client sets `AXEnhancedUserInterface`; coax Electron
  with `AXUIElementSetAttributeValue(axApp, "AXManualAccessibility", kCFBooleanTrue)`,
  then retry after ~200 ms (tree materializes async); caret still unreliable → use
  element-frame/mouse overlay fallback.
- **None:** terminals (screen buffer only, not the editable command line), secure
  fields (`kAXSecureTextFieldSubrole` — also blinds the tap via Secure Event Input).
- **Capability detection per focus change** by branching on the `AXError` from
  reading `kAXValueAttribute`: `success`+nonempty → use AX; `attributeUnsupported`
  → not text / Electron-not-built (force-enable, retry); `noValue` → empty or
  secure (check subrole); `cannotComplete`/`apiDisabled` → app hung or stale TCC
  cache → re-probe permission.
- **Shadow-buffer fallback** (AX value unavailable but keystrokes flow): maintain
  per-field `(buffer, virtualCaretIndex)`, apply printable/Backspace/arrows; reset
  on focus-change notifications and left-mouse-down. Honest limits: can't see
  pre-existing text, true caret index, or paste/mouse edits.

## 4. OpenAI call shape

Stream (`stream:true`) to paint the first word at TTFT. Chat Completions, stateless
(`store:false`, no `previous_response_id`). `max_tokens` 8–25 (biggest lever),
`stop:["\n"]`, `temperature` 0.2–0.4. No native fill-in-the-middle — implement as
prompt-engineered continuation:

```
System: You are an inline autocomplete engine. Continue the user's text from
exactly where it ends. Output ONLY the continuation — no quotes, no preamble, no
restating prior text. Continue at most one short phrase/sentence. If the text
already ends a thought, return empty.
User: <document text up to the caret>
```

Prompt caching is automatic ≥1024-token prefixes (stable content first). On GPT-5.x
set `reasoning_effort:"minimal"`/`"none"`. Expect first token ~0.3–0.7 s.

## 5. Local model

**Apple FoundationModels (macOS 26):**

```swift
import FoundationModels
let model = SystemLanguageModel.default
switch model.availability {
case .available: break
case .unavailable(let reason): fallToMLX()   // .deviceNotEligible / .appleIntelligenceNotEnabled / .modelNotReady
}
let session = LanguageModelSession(model: model) { "You are a concise autocomplete engine." }
session.prewarm()
for try await partial in session.streamResponse(to: textBeforeCaret) { updateGhostText(partial) }
```

Limits: 4,096-token context (`exceededContextWindowSize`), always-on guardrails, no
raw logits, background budget + thermal throttling, requires Apple Intelligence
enabled (M1+, ~7 GB assets). Pre-resident + `prewarm()` → warmed first-token beats
anything self-loaded. `huggingface/AnyLanguageModel` offers an API-compatible shim
to keep one code path across Apple model + MLX/GGUF fallback.

**MLX fallback:** `mlx-swift-lm` (`MLXLLM`/`MLXLMCommon`), 4-bit model from
`mlx-community`. Pick `Qwen2.5-0.5B-Instruct-4bit` (~531 tok/s, ~300–400 MB) → step
up to 1.5B/Llama-3.2-1B if quality is weak. ~20-token decode ≈ 40 ms.

## 6. Prior art to read

- **`Aeastr/CursorBounds`** — AX caret-rect + fallback ladder, isolated & reusable.
  The copy-from reference for caret positioning.
- **`johnbean393/KeyType`** (MIT) — cleanest license; modular blueprint:
  `MacContextCapture` / `CompletionUI` / `TextInsertion` / `ModelRuntime` /
  `Prompting`.
- **`FuJacob/cotabby`** (AGPL) — most-starred; has `ARCHITECTURE.md`; escalates to
  Screen Recording for visual context.
- **`mk668a/GhostType`** — smallest readable end-to-end (~6 files).
- **`espanso/espanso`** — reference for injection backends (auto by length,
  `clipboard_threshold` default 100 chars).

Cross-cutting lessons: (1) caret = `kAXBoundsForRangeParameterizedAttribute` +
frame/mouse fallback; (2) **no universal injection method** — ship several, pick per
length/app; (3) permissions = Accessibility (+ optional Screen Recording for visual
context); (4) license-watch if shipping commercially (KeyType MIT is cleanest).

## Top risks to design around now

1. Electron caret/value unreliability → element-frame + shadow-buffer fallback.
2. Secure Event Input dead zone → detect and disable, don't fight it.
3. CGEventTap self-disable + macOS 26 re-sign/TCC-cache races → tap health-checks,
   permission re-probes.
4. Confirm the OpenAI model id against live docs before hardcoding.
