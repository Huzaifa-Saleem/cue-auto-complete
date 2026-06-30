# Cue — Roadmap

Built feature-by-feature, one commit per feature. Checked items are done.

## Phase 0 — Foundation
- [x] Repository, license, `.gitignore`
- [x] README
- [x] Architecture doc
- [x] Roadmap

## Phase 1 — Menu-bar scaffold
- [x] `Package.swift` (SPM executable, AppKit)
- [x] Menu-bar app (`NSStatusItem`) skeleton, accessory activation policy
- [x] Menu with status, enable toggle, settings, quit
- [x] `build_app.sh` — assemble + ad-hoc sign a `.app` bundle, `--run`

## Phase 2 — Input capture
- [x] Permissions manager (Accessibility + Input Monitoring) + menu onboarding
- [x] `CGEventTap` keystroke monitor (typing activity; Tab/Esc interception in P4)
- [x] `AccessibilityReader`: focused element value, selected range, caret rect
- [x] `CompletionContext` model
- [x] Orchestrator wiring (debounced capture) + research notes (docs/RESEARCH.md)

## Phase 3 — Overlay
- [x] Borderless non-activating `NSPanel` overlay (click-through, all-Spaces)
- [x] Ghost-text rendering (SwiftUI), caret-rect → AppKit coord conversion + flip
- [x] Show / update / hide lifecycle, mouse/keyboard pass-through
- [x] Mouse fallback + on-screen clamping; standalone demo for verification

## Phase 4 — Engine + OpenAI
- [x] `CompletionProvider` protocol + `CompletionEngine` (cache, cancel, stream)
- [x] `OpenAIProvider` (streaming Chat Completions, gpt-4.1-nano, continuation)
- [x] End-to-end: type → suggest → Tab to accept → inject (Esc/edit dismisses)
- [x] `TextInjector` (CGEvent Unicode synthesis; secure-input guard; self-event
      sentinel). Pasteboard/AX fallbacks: later.
- [x] Keychain key storage + env override; completion self-test mode

## Phase 5 — Local model
- [x] `LocalProvider` (Apple FoundationModels, on-device, streaming)
- [x] Availability detection + graceful fallback to OpenAI
- [x] Engine selection in the menu (OpenAI / On-device), persisted; prewarm
- [ ] MLX small-model fallback for non-Apple-Intelligence Macs (optional/future)

## Phase 6 — Settings & polish
- [x] SwiftUI settings window (General / OpenAI / Privacy / About tabs)
- [x] Keychain API-key storage (env override; key status surfaced in UI)
- [x] Engine/model picker, debounce tuning slider
- [x] Per-app exclusions (add via file picker), secure-field guard
- [x] App icon (generated, reproducible) + first-run onboarding
- [x] `AppSettings` single source of truth; controller observes via Combine
- [ ] Global toggle hotkey, overlay Tab-hint affordance (later polish)

## Phase 7 — Context enrichment
- [x] App-aware prompting (tone/format per app: chat, email, code, shell, …)
- [x] Suffix awareness (don't repeat text after the cursor)
- [x] Electron AX coaxing (`AXManualAccessibility`) for Slack/VS Code/etc.
- [x] Mid-word guard (suppress suggestions inside an existing word)
- [x] Prefix-accept (type into a suggestion and it shrinks; no new request)
- [x] Optional screenshot/OCR visual context (opt-in, non-blocking, default off)
- [ ] Cross-element context (previous chat messages) — future

## Later / maybe
- [ ] Distribution: notarized DMG, auto-update
- [ ] Custom Input Method fallback for stubborn apps
- [ ] Multi-suggestion cycling
