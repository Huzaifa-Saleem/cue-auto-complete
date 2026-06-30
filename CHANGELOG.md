# Changelog

All notable changes to Cue are documented here. Dates are ISO-8601.

## [Unreleased]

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
