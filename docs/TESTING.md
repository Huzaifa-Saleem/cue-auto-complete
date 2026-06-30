# Cue — Testing & verification

Cue touches system-level input, so some checks need permissions and live typing.
Here's how to verify each layer.

## Build

```bash
swift build -c release            # compile
./Scripts/build_app.sh --run      # bundle, sign, launch
```

## Debug / self-test modes

These run instead of the normal app and print to stderr, so they're scriptable.

| Env var | What it does |
|---|---|
| `CUE_DEBUG=1` | Echo capture/engine activity to stderr while running normally |
| `CUE_OVERLAY_DEMO=1` | Render sample ghost text, print the panel's window number + frame, exit |
| `CUE_COMPLETE_TEST="<text>"` | Run one completion for `<text>` through the engine, print streamed partials + final, exit |
| `CUE_SETTINGS_DEMO=1` | Build the settings window, print its window number, exit |
| `CUE_OCR_TEST=1` | Capture + OCR the active display, print recognized char count, exit (needs Screen Recording) |

Examples:

```bash
# Overlay renders + registers with the window server
CUE_OVERLAY_DEMO=1 ./.build/release/Cue
# → OVERLAY_DEMO panel.isVisible=true windowNumber=… frame=… intersectsScreen=true

# End-to-end completion (needs a key)
OPENAI_API_KEY=sk-… CUE_COMPLETE_TEST="The quick brown" ./.build/release/Cue
# → COMPLETE_TEST partial="…"  …  COMPLETE_TEST final="fox jumps over the lazy dog"

# Graceful failure with no key
CUE_COMPLETE_TEST="hello" ./.build/release/Cue
# → COMPLETE_TEST final="<nil>"   (logged missing-key error, no crash)
```

## Providing an API key

Either set `OPENAI_API_KEY` in the environment, or store it in the Keychain (the
Settings UI will manage this; until then you can add it manually):

```bash
security add-generic-password -s io.infinitygames.cue -a openai-api-key -w "sk-…"
```

## Permissions

On first launch Cue requests **Accessibility** (and Input Monitoring on older
macOS). Grant it in System Settings → Privacy & Security → Accessibility, then
the menu-bar warning clears and the keystroke tap installs automatically (within
~2 s, no relaunch needed). Note: ad-hoc rebuilds change the code identity, so
macOS may ask again after each `build_app.sh`.

## Live end-to-end test (manual)

1. Provide a key (above) and launch `./Scripts/build_app.sh --run`.
2. Grant Accessibility.
3. Open TextEdit (the most reliable AX target) and start a sentence, e.g.
   `The weather today is`.
4. Pause ~0.2 s — dimmed ghost text should appear at the caret.
5. Press **Tab** to accept (text is injected) or **Esc** / keep typing to dismiss.

Reliable targets: TextEdit, Notes, Mail, Safari. Known-degraded: Electron apps
(Slack/VS Code — caret may be missing), terminals, secure/password fields
(intentionally skipped). See `docs/RESEARCH.md` for the per-app coverage matrix.
