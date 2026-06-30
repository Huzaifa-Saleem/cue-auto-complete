# Cue — Roadmap

Built feature-by-feature, one commit per feature. Checked items are done.

## Phase 0 — Foundation
- [x] Repository, license, `.gitignore`
- [x] README
- [x] Architecture doc
- [x] Roadmap

## Phase 1 — Menu-bar scaffold
- [ ] `Package.swift` (SPM executable, AppKit)
- [ ] Menu-bar app (`NSStatusItem`) skeleton, accessory activation policy
- [ ] Menu with status, enable toggle, settings, quit
- [ ] `build_app.sh` — assemble + ad-hoc sign a `.app` bundle, `--run`

## Phase 2 — Input capture
- [ ] Permissions manager (Accessibility + Input Monitoring) + onboarding
- [ ] `CGEventTap` keystroke monitor (typing activity + Tab/Esc interception)
- [ ] `AccessibilityReader`: focused element value, selected range, caret rect
- [ ] `CompletionContext` model

## Phase 3 — Overlay
- [ ] Borderless non-activating `NSPanel` overlay
- [ ] Ghost-text rendering anchored to the caret rect
- [ ] Show / update / hide lifecycle, mouse/keyboard pass-through

## Phase 4 — Engine + OpenAI
- [ ] `CompletionProvider` protocol + `CompletionEngine` (debounce, cache, cancel)
- [ ] `OpenAIProvider` (streaming, small fast model)
- [ ] End-to-end: type → suggest → Tab to accept → inject
- [ ] `TextInjector` (CGEvent synthesis + pasteboard fallback)

## Phase 5 — Local model
- [ ] `LocalProvider` (Apple Foundation Models on macOS 26, else MLX small model)
- [ ] Engine selection (cloud / local / auto)
- [ ] Model download/management UX if needed

## Phase 6 — Settings & polish
- [ ] SwiftUI settings window
- [ ] Keychain API-key storage
- [ ] Engine/model picker, debounce + trigger tuning
- [ ] Per-app exclusions, secure-field guard
- [ ] Visual polish, app icon, onboarding

## Phase 7 — Context enrichment
- [ ] Previous-message / paragraph context
- [ ] App-aware prompting (tone per app)
- [ ] Optional screenshot/OCR context
- [ ] Accuracy tuning & evaluation

## Later / maybe
- [ ] Distribution: notarized DMG, auto-update
- [ ] Custom Input Method fallback for stubborn apps
- [ ] Multi-suggestion cycling
