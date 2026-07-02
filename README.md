<div align="center">

# Cue

**Your writing assistant, everywhere on your Mac.**

Cue helps you write in *any* app — Mail, Slack, Notes, your browser, your editor,
the terminal. It autocompletes as you type, rewrites text on a shortcut, and
turns your voice into text. Like Copilot, but for everything you write.

### [⬇︎ Download the latest release](https://github.com/Huzaifa-Saleem/cue-auto-complete/releases/latest)

macOS 14+ · Apple Silicon · see [install notes](#install--run) below

</div>

---

## What it does

| Shortcut | Feature | What happens |
|---|---|---|
| *(just type)* | **Autocomplete** | Dimmed ghost text suggests what comes next. Press **Tab** to accept, keep typing to accept word-by-word, or **Esc** to dismiss. |
| **⌃⌥Space** | **Command palette** | A Spotlight-style launcher: insert the current suggestion, rewrite your selection, dictate, pause Cue, or type **“Ask AI”** anything and insert the result at your cursor. |
| **⌃⌥K** | **Rewrite** | Select text → pick an action (Professional, Casual, Fix Grammar, Concise, Expand, Summarize, Friendlier, Confident) → it replaces your selection in place. |
| **⌃⌥D** | **Dictate** | Press to start, speak, press again to stop. Your speech is transcribed on-device and typed into the focused field. |

Everything works in every app: Cue reads the text field via the macOS
Accessibility API, and falls back to copy/paste where an app doesn’t expose it.

## Two engines

- **OpenAI** (default) — highest quality. Uses `gpt-4.1-nano` for autocomplete and
  `gpt-4.1-mini` for rewrites. Add your API key in Settings (stored in your
  Keychain) or set `OPENAI_API_KEY`.
- **On-device (Apple Intelligence)** — private, offline, no key. Enable it in the
  menu (requires Apple Intelligence on Apple Silicon).

Dictation always runs a **local Whisper model** on-device — free, private, and
offline (downloaded once on first use).

## Requirements

- macOS 14 (Sonoma) or later — built and tested on macOS 26
- Apple Silicon recommended
- An OpenAI API key (optional; not needed for the on-device engine or dictation)

## Install & run

**Download (easiest):** grab the latest `Cue-macOS-AppleSilicon.zip` from the
[Releases page](https://github.com/Huzaifa-Saleem/cue-auto-complete/releases/latest),
unzip, and move **Cue.app** to Applications. Since the build isn’t notarized yet,
clear the quarantine flag once so macOS will open it:

```bash
xattr -dr com.apple.quarantine /Applications/Cue.app
```

**Or build from source:**

```bash
./Scripts/build_app.sh --run     # build a signed .app and launch it
```

On first launch, grant **Accessibility** (System Settings → Privacy & Security →
Accessibility → enable Cue) so Cue can read the field you’re typing in and insert
suggestions. For dictation, macOS will also ask for **Microphone** access.

Then open **Settings** from the menu-bar icon to add your API key and turn on the
features you want.

## Setting up each feature

- **Autocomplete** — on by default once Accessibility is granted. Just type.
- **Rewrite (⌃⌥K)** — on by default. Select text anywhere and press it.
- **Command palette (⌃⌥Space)** — on by default.
- **Dictation (⌃⌥D)** — turn on in **Settings → General → Voice-to-text**. The first
  time you dictate, Cue downloads a small Whisper model (~40–150 MB); a
  “Preparing voice model…” pill shows while it does.

## Privacy

- Keystrokes are processed in memory and never written to disk.
- With the **on-device** engine and dictation, nothing leaves your Mac.
- With the **OpenAI** engine, only the text needed for one suggestion is sent, and
  only after you pause typing.
- **Secure fields** (passwords) are never read, and you can exclude specific apps
  in **Settings → Privacy**.

## How it stays fast and quiet

Cue only asks the model at natural moments (after a word or a pause, never on
every keystroke or on deletions/navigation), caches results, and cancels
superseded requests. A confidence check suppresses low-quality suggestions, and a
rate limiter bounds cost and surfaces errors (bad key, rate limit) in the menu.

## Building from source

```bash
swift build -c release     # compile
swift test                 # run the test suite
./Scripts/build_app.sh     # assemble dist/Cue.app
swift Scripts/make_icon.swift   # regenerate the app icon
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the design and
[CHANGELOG.md](CHANGELOG.md) for the history.

## License

[MIT](LICENSE) © 2026 Huzaifa Saleem
