import AppKit
import ApplicationServices
import Carbon.HIToolbox

/// Captures the user's current text selection and replaces it — the basis of the
/// rewrite feature. Uses the Accessibility API where possible (no focus change),
/// and falls back to synthesizing ⌘C / ⌘V so it works in every app.
final class SelectionService {

    /// A captured selection plus the AX element it came from (if any), so we can
    /// write back to that exact element even after focus moves to Cue's palette.
    struct Selection {
        let text: String
        let element: AXUIElement?
    }

    private let systemWide = AXUIElementCreateSystemWide()

    init() {
        AXUIElementSetMessagingTimeout(systemWide, 0.3)
    }

    // MARK: - Capture

    /// Read the current selection (AX first, then ⌘C). Returns nil if nothing is
    /// selected. Must be called while the target app is frontmost.
    func capture() -> Selection? {
        if let (text, element) = axSelectedText(), !text.isEmpty {
            return Selection(text: text, element: element)
        }
        if let copied = copyViaClipboard(), !copied.isEmpty {
            return Selection(text: copied, element: nil)
        }
        return nil
    }

    private func focusedElement() -> AXUIElement? {
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        return (focused as! AXUIElement)
    }

    private func axSelectedText() -> (String, AXUIElement)? {
        guard let element = focusedElement() else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &value) == .success,
              let text = value as? String else { return nil }
        return (text, element)
    }

    private func copyViaClipboard() -> String? {
        let pb = NSPasteboard.general
        let saved = savePasteboard(pb)
        let before = pb.changeCount
        Keystrokes.commandKey(KeyCode.c)
        // Wait (bounded) for the app to write the copied text.
        let deadline = Date().addingTimeInterval(0.45)
        while pb.changeCount == before && Date() < deadline {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.02))
        }
        let text = pb.string(forType: .string)
        restorePasteboard(pb, saved)
        return text
    }

    // MARK: - Replace

    /// Replace the captured selection with `text`. Prefers AX write-back to the
    /// captured element; otherwise re-activates the target app and pastes.
    func replace(_ selection: Selection, with text: String, targetApp: NSRunningApplication?) {
        if let element = selection.element, axSetSelectedText(element, text) {
            return
        }
        // Clipboard fallback: focus the target and paste over the selection.
        targetApp?.activate()
        let pb = NSPasteboard.general
        let saved = savePasteboard(pb)
        pb.clearContents()
        pb.setString(text, forType: .string)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            Keystrokes.commandKey(KeyCode.v)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                self.restorePasteboard(pb, saved)
            }
        }
    }

    private func axSetSelectedText(_ element: AXUIElement, _ text: String) -> Bool {
        var settable: DarwinBoolean = false
        AXUIElementIsAttributeSettable(element, kAXSelectedTextAttribute as CFString, &settable)
        guard settable.boolValue else { return false }
        return AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, text as CFString) == .success
    }

    // MARK: - Pasteboard save/restore

    private func savePasteboard(_ pb: NSPasteboard) -> [NSPasteboardItem] {
        pb.pasteboardItems?.compactMap { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy.types.isEmpty ? nil : copy
        } ?? []
    }

    private func restorePasteboard(_ pb: NSPasteboard, _ items: [NSPasteboardItem]) {
        pb.clearContents()
        if !items.isEmpty { pb.writeObjects(items) }
    }
}
