# Cue — repo guide for Claude

Cue is a native macOS (Swift 6 / AppKit + SwiftUI) menu-bar app providing
system-wide AI text autocomplete. Non-sandboxed, Apple Silicon, macOS 14+ (built
on macOS 26).

## Build / run / test

```bash
swift build -c release            # compile the executable
swift test                        # run unit tests (CueTests)
./Scripts/build_app.sh            # assemble + ad-hoc-sign dist/Cue.app
./Scripts/build_app.sh --run      # …and (re)launch it
swift Scripts/make_icon.swift     # regenerate Resources/AppIcon.icns
```

Debug/self-test modes (print to stderr, then exit — scriptable without the UI):

```bash
CUE_OVERLAY_DEMO=1 ./.build/release/Cue                 # overlay renders on-screen
CUE_SETTINGS_DEMO=1 ./.build/release/Cue                # settings window builds
CUE_COMPLETE_TEST="The quick brown" ./.build/release/Cue   # run one completion (needs key)
CUE_ENGINE=local CUE_COMPLETE_TEST="hi" ./.build/release/Cue  # on-device engine
```

## Layout

```
Sources/Cue/
  main.swift                 entry point (NSApplication, .accessory)
  App/        AppDelegate, CueController (orchestrator), MenuBarController
  Input/      PermissionsManager, InputMonitor (CGEventTap), AccessibilityReader,
              TextInjector
  Engine/     CompletionProvider, CompletionEngine, OpenAIProvider, LocalProvider
              (Apple FoundationModels), Prompts, AppContextHint, LRUCache
  UI/         OverlayPanel, SuggestionView, OverlayController,
              SettingsView, SettingsWindowController
  Model/      CompletionContext, EngineChoice, CueError
  Support/    AppSettings (source of truth), KeychainStore, Debouncer, KeyCodes,
              InjectionMarker, Log, AppInfo
Tests/CueTests/   unit tests (@testable import Cue)
docs/        ARCHITECTURE, RESEARCH, ROADMAP, TESTING
```

## Pipeline

`InputMonitor` (tap) → `CueController` debounces → `AccessibilityReader` reads the
focused field/caret → `CompletionContext` → `CompletionEngine` (cache/cancel) →
provider streams → `OverlayController` shows ghost text → Tab → `TextInjector`.

`AppSettings.shared` is the single source of truth; `CueController` observes it via
Combine and applies side effects (start/stop tap, swap provider, retune debounce).

## Conventions

- One commit per feature; messages end with the Co-Authored-By trailer.
- Permissions (Accessibility / Input Monitoring) and the on-device model can't be
  granted/enabled programmatically — gate features on them and degrade gracefully.
- Keep the event-tap callback trivial (no AX/network on that thread).
- See `docs/RESEARCH.md` for the API specifics and per-app AX coverage matrix.
