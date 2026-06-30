# Cue — Architecture

Cue is a non-sandboxed native macOS menu-bar app written in Swift + AppKit. It
captures what you're typing in the focused text field of any application, asks a
completion engine what comes next, and renders the suggestion as ghost text anchored
to your caret. Pressing **Tab** accepts it.

This document describes the intended design. Implementation lands feature-by-feature;
see [ROADMAP.md](ROADMAP.md) for current status.

## Design goals

1. **Everywhere** — one install covers every app, via system APIs, not per-app hooks.
2. **Fast** — perceived latency in the tens of milliseconds. The host language is
   native (no GC pauses); the real latency budget is the model, so the engine layer
   leans on debouncing, caching, cancellation, streaming, and an optional on-device
   model.
3. **Accurate** — completions use the surrounding text and app context so they match
   what you're actually writing.
4. **Private & polite** — no keystroke logging to disk; secure fields and excluded
   apps are ignored; cloud calls send only the minimal context, only after a pause.

## Component map

```
┌─────────────────────────────────────────────────────────────────────┐
│                              Cue.app (menu bar)                       │
│                                                                       │
│  ┌────────────────┐   typing events    ┌──────────────────────────┐  │
│  │  InputMonitor  │ ─────────────────▶ │      CueController        │  │
│  │  (CGEventTap)  │                    │  (orchestrator / state)   │  │
│  └────────────────┘                    └─────────┬────────────────┘  │
│  ┌────────────────┐   focused text,              │                   │
│  │ Accessibility  │   caret rect          build  │  request          │
│  │   Reader (AX)  │ ─────────────────▶          ▼                    │
│  └────────────────┘                    ┌──────────────────────────┐  │
│                                        │   CompletionEngine        │  │
│  ┌────────────────┐   show/accept      │  (debounce·cache·cancel)  │  │
│  │ SuggestionView │ ◀───────────────── │      ├─ OpenAIProvider    │  │
│  │ (NSPanel ghost)│                    │      └─ LocalProvider     │  │
│  └────────────────┘                    └──────────────────────────┘  │
│  ┌────────────────┐                                                   │
│  │  TextInjector  │  ◀── accept (Tab) ── inserts the suggestion       │
│  └────────────────┘                                                   │
│                                                                       │
│  Settings (SwiftUI)   ·   Keychain   ·   PermissionsManager           │
└─────────────────────────────────────────────────────────────────────┘
```

## Modules

- **InputMonitor** — a `CGEventTap` on the global keyboard stream. It detects typing
  activity (to trigger requests) and intercepts the accept/dismiss keys (Tab / Esc)
  when a suggestion is visible. Requires *Input Monitoring* permission. Keystrokes
  are never persisted.

- **AccessibilityReader** — uses `AXUIElement` / `AXObserver` to read the focused
  element's value, selected range, and the screen rectangle of the caret
  (`kAXBoundsForRangeParameterizedAttribute`). This is the primary, highest-fidelity
  source of "what is to the left of the cursor." Requires *Accessibility* permission.
  When an app doesn't expose AX text (some Electron/terminal/secure fields), Cue
  degrades gracefully (see Fallbacks).

- **CueController** — the orchestrator. Owns the state machine
  (`idle → collecting → requesting → suggesting → accepted/dismissed`), decides when
  to request, and wires capture → engine → overlay → injection.

- **CompletionEngine** — provider-agnostic. Adds **debounce** (wait for a typing
  pause), an **LRU cache** keyed on context, **in-flight cancellation** (a newer
  keystroke cancels the older request), and a short **prefix-match** path so a cached
  longer suggestion can be re-shown instantly as you type into it.
  - `CompletionProvider` protocol: `func complete(_ ctx: CompletionContext) async throws -> CompletionResult`.
  - **OpenAIProvider** — streaming Chat/Responses call to a small, low-latency model.
  - **LocalProvider** — on-device model (Apple Foundation Models on macOS 26 if
    available, otherwise an MLX small model) for instant, private, offline
    completions.

- **SuggestionView / OverlayWindow** — a borderless, non-activating `NSPanel`
  (`.statusBar`-level, ignores mouse) that draws the ghost suggestion at the caret
  rectangle reported by AX. Falls back to near-the-mouse positioning if no caret rect
  is available.

- **TextInjector** — inserts an accepted suggestion. Primary path: synthesize the
  characters via `CGEvent` keyboard events (works even where AX is read-only).
  Secondary: pasteboard + ⌘V for long insertions. The injector restores the
  pasteboard afterward.

- **Settings / Keychain / PermissionsManager** — SwiftUI settings window, secure API
  key storage in the Keychain, and a guided permissions onboarding flow.

## Data flow (one completion)

1. `InputMonitor` sees a key event → tells `CueController` the user is typing.
2. After the debounce window with no further keys, `CueController` asks
   `AccessibilityReader` for the focused element's text + caret rect.
3. It builds a `CompletionContext` (text before caret, optional text after, app
   bundle id, optional recent-context) and calls `CompletionEngine.complete`.
4. The engine checks the cache; on miss it calls the active provider (streaming).
5. The first usable suggestion is rendered by `SuggestionView` at the caret.
6. **Tab** → `TextInjector` inserts it; **Esc** or any other edit → dismiss.

## Latency strategy

- Debounce typing (≈120–250 ms, tunable) so we don't fire on every keystroke.
- Cache by context hash; reuse a previous suggestion's tail when the user types a
  matching prefix (zero round-trips while accepting word-by-word).
- Cancel superseded in-flight requests immediately.
- Stream tokens and show the first chunk as soon as it arrives.
- Offer a local model so the round-trip is on-device (no network at all).

## Privacy & safety

- No keystroke or text content is written to disk.
- Secure text fields (`AXSecureTextField`/password fields) are never read.
- A per-app exclusion list lets users block sensitive apps; cloud requests are
  gated behind opt-in and only sent after a typing pause.
- The API key lives in the Keychain, never in plaintext config.

## Fallbacks

- **No AX text** (app doesn't expose it): fall back to the buffer of recent
  keystrokes captured by `InputMonitor` for "text before caret," and anchor the
  overlay near the mouse/last-key location.
- **No network / no key**: switch to (or require) the local engine.
- **No permissions**: the menu bar shows a clear "needs permission" state and links
  straight to the relevant System Settings pane.

## Non-goals (for now)

- iOS / iPadOS.
- A custom system keyboard / Input Method (IMK) — revisit only if AX + event taps
  prove insufficient for key target apps.
- Cloud sync of settings or history.
