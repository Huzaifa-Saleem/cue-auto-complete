import CoreGraphics
import Foundation

/// Everything a completion provider needs to suggest the next text, derived from
/// a `FocusedTextState`. This is the unit of work passed to the engine.
struct CompletionContext: Equatable {
    /// Text immediately to the left of the caret (what the user has written).
    let textBeforeCaret: String
    /// Text to the right of the caret (for fill-in-the-middle awareness).
    let textAfterCaret: String
    /// Bundle id of the app being typed into, for tone/format adaptation.
    let appBundleID: String?
    /// AX role of the focused element.
    let elementRole: String
    /// Caret rectangle in screen coordinates (top-left origin), if known.
    let caretScreenRect: CGRect?

    /// Optional OCR'd text from the screen, when the screen-context feature is on.
    var screenContext: String?

    /// Human-readable app name (e.g. "Slack") for the prompt.
    var appName: String?
    /// Focused window title (e.g. "#general", "main.py — myproject").
    var windowTitle: String?
    /// Recent distinct things the user wrote, oldest first.
    var recentHistory: [String] = []

    /// A stable key for caching, independent of caret geometry.
    var cacheKey: String {
        let screen = screenContext.map { String($0.hashValue) } ?? "-"
        let history = String(recentHistory.joined(separator: "\u{1E}").hashValue)
        return "\(appBundleID ?? "?")|\(elementRole)|\(windowTitle ?? "-")|\(screen)|\(history)|\(textBeforeCaret)\u{1F}\(textAfterCaret)"
    }

    /// True when there's nothing meaningful to complete from.
    var isEmpty: Bool {
        textBeforeCaret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// True when the caret sits inside an existing word (a letter/number follows
    /// it). Completing there inserts into the middle of a word, which is almost
    /// always wrong, so we suppress suggestions in that case.
    var caretSplitsWord: Bool {
        guard let next = textAfterCaret.first else { return false }
        return next.isLetter || next.isNumber
    }

    /// True when the caret is at a clean insertion point: nothing follows, or only
    /// whitespace / a closing bracket. Completing before other text (e.g. `foo|,`)
    /// tends to duplicate or clash, so we suppress there.
    var rightContextIsClear: Bool {
        guard let n = textAfterCaret.first else { return true }
        return n.isWhitespace || ")]}>".contains(n)
    }
}

extension CompletionContext {
    /// Build a context from a focused-text snapshot, splitting the value at the
    /// caret. Caps the amount of surrounding text so requests stay small/fast.
    init(state: FocusedTextState, maxBefore: Int = 2000, maxAfter: Int = 500) {
        let (before, after) = Self.split(state.value, atUTF16Offset: state.selectedRange.location)
        self.textBeforeCaret = String(before.suffix(maxBefore))
        self.textAfterCaret = String(after.prefix(maxAfter))
        self.appBundleID = state.bundleID
        self.elementRole = state.role
        self.caretScreenRect = state.caretRect
    }

    /// Build a context from the keystroke shadow buffer, for apps that don't
    /// expose editable text to Accessibility. There's no known text after the
    /// caret; the anchor rect (if any) comes from the focused element's frame.
    init(shadowTextBeforeCaret before: String, appBundleID: String?, caretScreenRect: CGRect?, maxBefore: Int = 2000) {
        self.textBeforeCaret = String(before.suffix(maxBefore))
        self.textAfterCaret = ""
        self.appBundleID = appBundleID
        self.elementRole = "shadow"
        self.caretScreenRect = caretScreenRect
        self.screenContext = nil
    }

    /// Split a string at a UTF-16 offset into (before, after). Falls back to
    /// (whole, "") if the offset is out of range or splits a surrogate pair.
    static func split(_ string: String, atUTF16Offset offset: Int) -> (Substring, Substring) {
        let utf16 = string.utf16
        guard offset >= 0,
              let u16Index = utf16.index(utf16.startIndex, offsetBy: offset, limitedBy: utf16.endIndex),
              let index = u16Index.samePosition(in: string) else {
            return (Substring(string), Substring())
        }
        return (string[..<index], string[index...])
    }
}
