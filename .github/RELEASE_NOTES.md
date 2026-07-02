## Cue — your writing assistant, everywhere on your Mac

Autocomplete as you type, rewrite text on a shortcut, and dictate — in any app.

### Install

1. Download **`Cue-macOS-AppleSilicon.zip`** below and unzip it.
2. Drag **Cue.app** into your **Applications** folder.
3. Because this build isn’t notarized by Apple yet, macOS Gatekeeper will block it
   the first time. To open it, run this once in Terminal:

   ```bash
   xattr -dr com.apple.quarantine /Applications/Cue.app
   ```

   Then double-click Cue. (Alternatively: right-click Cue.app → **Open** → **Open**.)

### First run

- Grant **Accessibility** when prompted (System Settings → Privacy & Security →
  Accessibility → enable Cue) so Cue can read the field you’re typing in and
  insert suggestions.
- For **dictation**, macOS will also ask for **Microphone** access.
- Open **Settings** from the menu-bar icon to add your **OpenAI API key** — or
  switch to the **on-device** engine (no key, fully offline).

### Shortcuts

| Shortcut | Feature |
|---|---|
| *(type)* | Autocomplete — press **Tab** to accept |
| **⌃⌥Space** | Command palette (suggestions, rewrite, dictate, Ask AI) |
| **⌃⌥K** | Rewrite the selected text |
| **⌃⌥D** | Dictate (on-device) |

### Requirements

- macOS 14 (Sonoma) or later
- Apple Silicon (M-series)

Verify your download against `Cue-macOS-AppleSilicon.zip.sha256` if you like.
Full docs in the [README](https://github.com/Huzaifa-Saleem/cue-auto-complete).
