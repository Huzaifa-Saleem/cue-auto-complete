import AppKit
import ApplicationServices

/// A snapshot of the focused editable text element.
struct FocusedTextState {
    /// Full text contents of the focused element.
    let value: String
    /// Caret / selection range, in UTF-16 offsets into `value`.
    let selectedRange: CFRange
    /// Screen rectangle of the caret (top-left origin, Quartz coords). May be nil
    /// if the app doesn't expose bounds-for-range.
    let caretRect: CGRect?
    /// AX role (e.g. "AXTextField", "AXTextArea").
    let role: String
    /// Bundle id of the frontmost app, for app-aware behavior.
    let bundleID: String?
    /// Screen frame of the focused element (top-left origin), used to anchor the
    /// overlay when a precise caret rect isn't available.
    var elementFrame: CGRect? = nil
}

/// Reads the system-wide focused UI element via the Accessibility API to extract
/// the text being edited and where the caret is on screen.
///
/// Requires Accessibility permission. Secure (password) fields are deliberately
/// never read.
final class AccessibilityReader {

    private let systemWide = AXUIElementCreateSystemWide()
    private var coaxedPIDs = Set<pid_t>()

    init() {
        // Never block the main thread (which also services the event tap) for
        // more than 250ms on any AX round-trip. Setting the timeout on the
        // system-wide element applies to all elements without a specific timeout.
        AXUIElementSetMessagingTimeout(systemWide, 0.25)
    }

    /// Reads the current focused text element, or nil if there isn't an editable
    /// one (or it's a secure field, or AX text isn't exposed).
    func readFocusedText() -> FocusedTextState? {
        guard let element = focusedElement() else { return nil }
        coaxAccessibilityTree(for: element)

        let role = string(element, kAXRoleAttribute) ?? ""
        let subrole = string(element, kAXSubroleAttribute) ?? ""

        // Never read secure text fields.
        if subrole == "AXSecureTextField" || role == "AXSecureTextField" {
            return nil
        }

        guard let value = string(element, kAXValueAttribute) else { return nil }

        let range = selectedRange(element)
            ?? CFRange(location: value.utf16.count, length: 0)
        let caret = caretRect(element, near: range)
        let bundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier

        return FocusedTextState(
            value: value,
            selectedRange: range,
            caretRect: caret,
            role: role,
            bundleID: bundleID,
            elementFrame: elementFrame(element)
        )
    }

    /// Title of the frontmost app's focused window (e.g. "#general",
    /// "main.py — myproject"), for prompt context.
    func focusedWindowTitle() -> String? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        guard let winRef = copyAttribute(axApp, kAXFocusedWindowAttribute),
              CFGetTypeID(winRef) == AXUIElementGetTypeID() else { return nil }
        let title = string(winRef as! AXUIElement, kAXTitleAttribute)
        return (title?.isEmpty == false) ? title : nil
    }

    /// Screen frame of the frontmost app's focused window, used as a coarse
    /// anchor when a focused text element/caret isn't available.
    func focusedWindowFrame() -> CGRect? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        guard let winRef = copyAttribute(axApp, kAXFocusedWindowAttribute),
              CFGetTypeID(winRef) == AXUIElementGetTypeID() else { return nil }
        return elementFrame(winRef as! AXUIElement)
    }

    /// Screen frame of an element from its AX position + size.
    private func elementFrame(_ element: AXUIElement) -> CGRect? {
        guard let posRef = copyAttribute(element, kAXPositionAttribute),
              CFGetTypeID(posRef) == AXValueGetTypeID(),
              let sizeRef = copyAttribute(element, kAXSizeAttribute),
              CFGetTypeID(sizeRef) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(posRef as! AXValue, .cgPoint, &origin),
              AXValueGetValue(sizeRef as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    private func copyAttribute(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value
    }

    /// The currently focused AX element, system-wide.
    func focusedElement() -> AXUIElement? {
        var focused: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(
            systemWide, kAXFocusedUIElementAttribute as CFString, &focused
        )
        guard err == .success, let focused,
              CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        return (focused as! AXUIElement)
    }

    /// Electron apps (Slack, VS Code, Discord, …) build their accessibility tree
    /// lazily and expose nothing until a client asks for it. Setting
    /// `AXManualAccessibility` on the app element once per process coaxes them
    /// into exposing editable text. The tree materializes asynchronously, so the
    /// benefit shows up on subsequent keystrokes, not necessarily this one.
    private func coaxAccessibilityTree(for element: AXUIElement) {
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success, !coaxedPIDs.contains(pid) else { return }
        // Bound the set; clearing occasionally also lets a reused pid (old process
        // quit, new one assigned the same pid) get coaxed again.
        if coaxedPIDs.count >= 128 { coaxedPIDs.removeAll(keepingCapacity: true) }
        coaxedPIDs.insert(pid)
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
    }

    // MARK: - Attribute helpers

    private func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value else { return nil }
        return value as? String
    }

    private func selectedRange(_ element: AXUIElement) -> CFRange? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            element, kAXSelectedTextRangeAttribute as CFString, &value
        ) == .success, let value,
            CFGetTypeID(value) == AXValueGetTypeID() else { return nil }

        let axValue = value as! AXValue
        guard AXValueGetType(axValue) == .cfRange else { return nil }
        var range = CFRange()
        guard AXValueGetValue(axValue, .cfRange, &range) else { return nil }
        return range
    }

    /// Screen rect of the caret, derived from a (possibly zero-length) range.
    private func caretRect(_ element: AXUIElement, near range: CFRange) -> CGRect? {
        // Bounds for a zero-length range can be empty; ask for at least 1 unit so
        // we get a usable rectangle to anchor the overlay to. If the caret is at
        // the very end, anchor off the preceding character instead.
        let location = max(range.location - (range.length == 0 ? 1 : 0), 0)
        var probe = CFRange(location: location, length: max(range.length, 1))

        guard let axRange = AXValueCreate(.cfRange, &probe) else { return nil }

        var bounds: CFTypeRef?
        let err = AXUIElementCopyParameterizedAttributeValue(
            element,
            kAXBoundsForRangeParameterizedAttribute as CFString,
            axRange,
            &bounds
        )
        guard err == .success, let bounds,
              CFGetTypeID(bounds) == AXValueGetTypeID() else { return nil }

        let axBounds = bounds as! AXValue
        guard AXValueGetType(axBounds) == .cgRect else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(axBounds, .cgRect, &rect) else { return nil }
        return rect
    }
}
