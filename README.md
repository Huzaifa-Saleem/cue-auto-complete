<div align="center">

# Cue

**Your writing assistant, everywhere on your Mac.**

Cue is a native macOS menu-bar app that suggests what you're about to type — in any
app. Terminal, Slack, VS Code, your browser, Mail, Notes — if there's a text field,
Cue completes it. Like GitHub Copilot, but for everything you write.

Press <kbd>Tab</kbd> to accept. That's it.

</div>

---

> **Status: working v0.1.** The full pipeline is in place — capture → suggest →
> Tab-to-accept — with both a cloud (OpenAI) and an on-device (Apple
> Intelligence) engine, a native settings window, and an app icon. Add a key (or
> enable Apple Intelligence), grant Accessibility, and it runs. See
> [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the design,
> [docs/ROADMAP.md](docs/ROADMAP.md) for status, and
> [docs/TESTING.md](docs/TESTING.md) to try it.
>
> **What works today:** system-wide capture via Accessibility + a keystroke tap;
> streaming completions (OpenAI `gpt-4.1-nano` or the on-device model); a
> caret-anchored ghost-text overlay; Tab to accept / Esc to dismiss; app-aware
> prompting; per-app exclusions; secure-field and mid-word guards; a tabbed
> Settings window with Keychain-backed key storage.

## Why Cue

- **Everywhere.** Works system-wide via the macOS Accessibility API — not a browser
  extension, not a single-app plugin. One install, every text field.
- **Fast.** Native Swift, aggressive debouncing, response caching, and an optional
  fully-local model mean suggestions appear in tens of milliseconds.
- **Context-aware.** Cue reads the surrounding text (and, optionally, recent screen
  context) so completions match what you're actually writing.
- **Your choice of brain.** Use OpenAI for top quality, or run a small local model
  on-device for zero-latency, zero-cost, fully-private completions.
- **Native & unobtrusive.** A menu-bar app with a clean overlay. No dock clutter,
  no Electron, no telemetry.

## How it works (the short version)

```
   You type  ──▶  Cue reads the focused text field (Accessibility API)
                        │
                        ▼
              Debounce + cache + build context
                        │
                        ▼
        Completion engine  ──▶  OpenAI  ·  or  ·  on-device model
                        │
                        ▼
        Ghost-text overlay at your caret  ──▶  Tab to accept
```

The deep dive lives in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Requirements

- macOS 14 Sonoma or later (built and tested on macOS 26)
- Apple Silicon recommended (required for the on-device model)
- An OpenAI API key (optional, if you use the cloud engine)

## Build & run

```bash
# Build a signed .app bundle and launch it
./Scripts/build_app.sh --run
```

On first launch, Cue will ask for **Accessibility** and **Input Monitoring**
permission in System Settings → Privacy & Security. These let it read the text
you're editing and watch for the keystrokes that trigger suggestions. Cue does not
log, store, or transmit your keystrokes anywhere except — when you opt into the
cloud engine — the text needed to generate a single completion.

## Privacy

- Keystrokes are processed in-memory only and never written to disk.
- With the **local** engine, nothing leaves your Mac.
- With the **OpenAI** engine, only the immediate context needed for a completion is
  sent, and only after you pause typing. You can exclude apps (e.g. password
  managers) and Cue always ignores secure text fields.

## License

[MIT](LICENSE) © 2026 Huzaifa Saleem
