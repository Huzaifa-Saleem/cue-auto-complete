# Changelog

All notable changes to Cue are documented here. Dates are ISO-8601.

## [Unreleased]

### Enterprise shell: sign-in, animated onboarding, themeable UI

Cue now opens with a polished first-run experience instead of dropping you
straight into a menu-bar utility.

- **Sign in** — an account step (email, plus a real Sign in with Apple attempt),
  with an **Account** section in Settings and the menu bar (avatar, sign out,
  replay onboarding).
- **Animated onboarding** — a Dock-visible welcome window with an Arc-style
  gradient hero, progress dots, and spring transitions: Sign in → Welcome →
  Your shortcuts → Permissions → API key → Personalize.
- **Theme + accent** — six Arc-"spaces" accent presets (Graphite, Blue, Violet,
  Sunset, Forest, Rose); the base UI stays clean and editorial, the accent flows
  through primary actions, highlights, and system controls. New **Appearance**
  settings tab.
- **Motion** — animated hero, hover lifts, snappy selection, palette fade-in.
- **Guide** settings tab documenting every feature and shortcut.

### Command palette (⌃⌥Space) — the unified launcher

Press **⌃⌥Space** anywhere to open a Spotlight-style palette that's always
correctly positioned (screen-centered) — which sidesteps the caret-position
problem in apps that hide it. From the palette you can: insert the current
autocomplete suggestion, run any rewrite action on the selection, start
dictation, pause/resume Cue, open Settings, or type a free **"Ask AI"** prompt
("write a reply saying I'll be late", "translate to Spanish") and insert the
result at your cursor. Pause/Resume moved here from the old ⌃⌥Space toggle.

### Voice-to-text / dictation (⌃⌥D)

Press **⌃⌥D** to start dictating, speak, and press it again to stop — the
transcription is typed into whatever field is focused. Runs a local **Whisper**
model on-device (via WhisperKit / CoreML), downloaded once on first use — free,
private, and fully offline. Enable it in Settings → General → Voice-to-text
(choose tiny/base/small). A small "Listening…" pill shows while recording.

### Rewrite / transform text (⌃⌥K)

Cue is now a writing assistant, not just autocomplete. Select text in any app,
press **⌃⌥K**, and pick a transformation — Improve, Professional, Casual, Fix
Spelling & Grammar, Concise, Expand, Summarize, Friendlier, Confident. The
result replaces your selection in place. Works everywhere via the Accessibility
API with a copy/paste fallback, so there's no caret-position dependency. Uses a
stronger model by default (`gpt-4.1-mini`, configurable).

### Recommendation engine — enterprise-grade reliability

A ground-up rework of *when* Cue suggests and *whether* it shows a completion, so
it triggers reliably without noisy or incorrect ghost text.

- **TriggerPolicy** — requests fire only at real moments. A per-keystroke
  classifier (word / boundary / delete / navigate / submit / ignore) plus an
  accept-cooldown and a hard rate floor mean deletions, arrows, Enter, and
  chords no longer fire requests. A context gate requires enough text, a long
  enough current word, and a clear right-context (no mid-word/mid-line requests).
- **Confidence gate** — the default model (`gpt-4.1-nano`) now returns token
  logprobs; a completion is suppressed if its mean token probability is below
  threshold (stricter for very short ones) or any token is too unlikely — the
  main defense against fluent-but-wrong suggestions. A single `SuggestionGate`
  also suppresses duplicates of following text, echoes of typed/history/screen
  text, re-suggestions of just-deleted text, dangling punctuation, and
  over-long output. The engine caches raw output and re-gates on every delivery.
- **Modality-aware generation** — per-app profiles set token budget,
  temperature, stop, and single/multi-line (terse for chat, longer multi-line
  for code, deterministic for shell). Suffix-aware prompting (`<|cursor|>`) fills
  in the middle without repeating what follows.
- **RequestGovernor** — circuit breaker + rate limiter: a bad key (401/403) or
  missing model (404) pauses requests until fixed (surfaced in the menu), 429
  honors `Retry-After`, and a 60/min cap bounds cost. Bounded request timeouts.
- **Reliability** — event tap self-heals on sleep/wake; Accessibility calls are
  time-bounded so a hung app can't freeze the tap; diagnostics write off the
  main thread. Default model is now `gpt-4.1-nano` (deterministic, scorable);
  gpt-5.x stay selectable.

### Added
- **Prefix-accept**: type the next character(s) of a suggestion and it shrinks
  instead of dismissing — accept word-by-word with no new request.
- **Global toggle hotkey** (⌃⌥Space) to pause/resume from any app; toggleable
  in Settings.
- **Opt-in screen context**: when enabled, reads visible on-screen text via
  ScreenCaptureKit + Vision OCR (cached, non-blocking) so suggestions can use
  surrounding context. Off by default; requires Screen Recording permission.

### Fixed
- Stale streamed callbacks could re-show a dismissed suggestion or cause
  duplicate/garbage injection (added a request-generation guard).
- Data race on the OpenAI model setting; UTF-16 surrogate pairs could be split
  during injection; AX force-casts hardened against misbehaving apps.

## [0.1.0] — 2026-07-01

First working version: system-wide AI autocomplete on macOS.

### Added
- **Menu-bar app** (accessory, no Dock icon) with active/paused state, engine
  picker, permission status, settings, and quit.
- **Input capture** via an active `CGEventTap` (keystroke trigger + Tab/Esc
  interception) and the Accessibility API (focused text, selection, caret rect).
  Secure fields are skipped; permissions are requested and deep-linked.
- **Ghost-text overlay**: a borderless, click-through, non-activating `NSPanel`
  anchored at the caret (with AX→AppKit coordinate flip and mouse fallback).
- **Completion engine**: provider-agnostic, with an LRU cache, streaming, and
  in-flight cancellation of superseded requests.
- **OpenAI provider**: streaming Chat Completions (`gpt-4.1-nano` default),
  stateless, continuation-style prompting.
- **On-device provider**: Apple FoundationModels (Apple Intelligence) — private,
  offline, no key — with availability detection and graceful fallback.
- **Text injection** via `CGEvent` Unicode synthesis, with a secure-input guard
  and a self-event sentinel to avoid feedback loops.
- **Settings window** (SwiftUI, tabbed): enable toggle, engine + model choice,
  suggestion-delay slider, live permission status, Keychain-backed API key,
  per-app exclusions, and About.
- **Context awareness**: app-aware prompting (chat / email / code / shell / …),
  suffix awareness, Electron AX coaxing, and a mid-word suppression guard.
- **App icon**, generated reproducibly by `Scripts/make_icon.swift`.
- **Build tooling**: `Scripts/build_app.sh` assembles and ad-hoc-signs the
  `.app`; unit tests for the core logic.

### Known limitations
- Electron caret position and some terminals don't expose AX text reliably.
- The on-device engine requires Apple Intelligence enabled (Apple Silicon).
- Not yet notarized for distribution; ad-hoc rebuilds re-prompt for permissions.

[0.1.0]: https://example.invalid/cue/releases/0.1.0
