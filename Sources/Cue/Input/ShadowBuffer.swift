import CoreGraphics

/// Reconstructs the text the user is typing from raw key events, for apps that
/// don't expose their text to the Accessibility API (terminals, Electron, some
/// web fields). It's a best-effort mirror of the current line/field: it can't see
/// pre-existing text, the true caret, or mouse/paste edits — so the controller
/// resets it on app switches and mouse clicks.
///
/// Never fed during Secure Event Input (password entry routes keys around the
/// tap, so nothing arrives anyway).
final class ShadowBuffer {

    private(set) var text = ""
    private var caret = 0            // caret position as a Character offset

    var textBeforeCaret: String {
        String(text.prefix(min(caret, text.count)))
    }

    var charAfterCaret: Character? {
        let c = min(caret, text.count)
        guard c < text.count else { return nil }
        return text[text.index(text.startIndex, offsetBy: c)]
    }

    /// See `CompletionContext.rightContextIsClear`.
    var rightContextIsClear: Bool {
        guard let n = charAfterCaret else { return true }
        return n.isWhitespace || ")]}>".contains(n)
    }

    func reset() {
        text = ""
        caret = 0
    }

    /// Apply a key event to the buffer.
    func apply(keyCode: CGKeyCode, characters: String?, flags: CGEventFlags) {
        // Command/Control chords are shortcuts (Cmd-A, Cmd-Z, …) we can't model —
        // reset rather than corrupt the buffer.
        if flags.contains(.maskCommand) || flags.contains(.maskControl) {
            reset()
            return
        }

        switch keyCode {
        case KeyCode.returnKey, 76:      // Return / keypad Enter → line submitted or wrapped
            reset()
        case 51:                         // Delete (backspace)
            backspace()
        case 117:                        // Forward delete
            forwardDelete()
        case 123:                        // ←
            if caret > 0 { caret -= 1 }
        case 124:                        // →
            if caret < text.count { caret += 1 }
        case 125, 126:                   // ↓ ↑ — row change we can't track
            reset()
        case 115:                        // Home
            caret = 0
        case 119:                        // End
            caret = text.count
        case KeyCode.escape:
            break                        // Esc doesn't edit text; leave buffer as-is
        default:
            if let c = characters, Self.isInsertable(c) { insert(c) }
        }
    }

    /// Directly record text that was injected (an accepted suggestion), so the
    /// buffer stays in sync with the field.
    func recordInserted(_ s: String) {
        insert(s)
    }

    // MARK: - Edits

    private func insert(_ s: String) {
        let clamped = min(caret, text.count)
        let idx = text.index(text.startIndex, offsetBy: clamped)
        text.insert(contentsOf: s, at: idx)
        caret = clamped + s.count
    }

    private func backspace() {
        guard caret > 0, !text.isEmpty else { return }
        let clamped = min(caret, text.count)
        let idx = text.index(text.startIndex, offsetBy: clamped)
        text.remove(at: text.index(before: idx))
        caret = clamped - 1
    }

    private func forwardDelete() {
        guard caret < text.count else { return }
        let idx = text.index(text.startIndex, offsetBy: caret)
        text.remove(at: idx)
    }

    /// True for ordinary printable input; rejects control chars and the private-use
    /// scalars macOS uses for arrow/function keys in `characters`.
    static func isInsertable(_ s: String) -> Bool {
        guard !s.isEmpty else { return false }
        return s.unicodeScalars.allSatisfy { scalar in
            scalar.value >= 0x20 && scalar.value != 0x7F && !(0xF700...0xF8FF).contains(scalar.value)
        }
    }
}
