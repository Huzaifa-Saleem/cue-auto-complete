import CoreGraphics
import Foundation

/// Classifies a keystroke by what it does to the text, so the trigger policy can
/// decide whether it's a moment worth requesting a completion. Determined purely
/// from the keycode + produced characters — no AX or network work.
enum EditKind: Equatable {
    case insertWord      // a letter/digit mid-word
    case insertBoundary  // space, punctuation, closing bracket — a natural pause
    case delete          // backspace / forward-delete
    case navigate        // arrows, home/end, page up/down
    case submit          // Return / Enter
    case ignore          // Tab, Esc, and non-text keys

    static func classify(keyCode: CGKeyCode, characters: String?) -> EditKind {
        switch keyCode {
        case 51, 117:                                     // delete, forward delete
            return .delete
        case 123, 124, 125, 126, 115, 116, 119, 121, 114: // arrows, home/end, pgup/pgdn, help
            return .navigate
        case KeyCode.returnKey, 76:                       // Return, keypad Enter
            return .submit
        case KeyCode.escape, KeyCode.tab:
            return .ignore
        default:
            guard let c = characters, ShadowBuffer.isInsertable(c),
                  let u = c.unicodeScalars.first else { return .ignore }
            let boundary = CharacterSet.whitespaces
                .union(.punctuationCharacters)
                .union(CharacterSet(charactersIn: ")]}>\"'`"))
            return boundary.contains(u) ? .insertBoundary : .insertWord
        }
    }
}
