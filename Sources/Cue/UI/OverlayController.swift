import AppKit
import SwiftUI

/// Presents and positions the ghost-text overlay at the caret.
///
/// Accepts the caret rectangle in Accessibility coordinates (top-left origin,
/// global) and converts to AppKit's bottom-left screen space. Falls back to the
/// mouse location when no caret rect is available (e.g. Electron/terminals).
final class OverlayController {

    private let panel = OverlayPanel()
    private var hosting: NSHostingView<SuggestionView>?

    private(set) var isVisible = false
    private(set) var currentSuggestion = ""
    private var lastCaretRect: CGRect?
    private var lastLineHeight: CGFloat?

    // MARK: - Public API

    /// Show (or update) a suggestion anchored to the AX caret rectangle.
    func show(_ suggestion: String, atCaretRect caretRect: CGRect?, lineHeight: CGFloat? = nil) {
        lastCaretRect = caretRect
        lastLineHeight = lineHeight
        render(suggestion)
        position()
        panel.orderFrontRegardless()
        isVisible = true
    }

    /// Replace the suggestion text while keeping the current anchor (used while
    /// the completion streams in).
    func update(_ suggestion: String) {
        guard isVisible else { return }
        render(suggestion)
        position()
    }

    func hide() {
        guard isVisible else { return }
        panel.orderOut(nil)
        isVisible = false
        currentSuggestion = ""
    }

    // MARK: - Rendering

    private func render(_ suggestion: String) {
        currentSuggestion = suggestion
        let height = lastCaretRect?.height ?? lastLineHeight
        let view = SuggestionView(text: suggestion, fontSize: Self.fontSize(forCaretHeight: height))
        if let hosting {
            hosting.rootView = view
        } else {
            let h = NSHostingView(rootView: view)
            h.autoresizingMask = [.width, .height]
            panel.contentView = h
            hosting = h
        }
        let size = hosting?.fittingSize ?? .zero
        panel.setContentSize(size)
    }

    private static func fontSize(forCaretHeight height: CGFloat?) -> CGFloat {
        guard let height, height > 1 else { return NSFont.systemFontSize }
        // Caret height ≈ line height; the glyphs are a bit shorter than the line.
        return min(max(height * 0.72, 11), 28)
    }

    // MARK: - Positioning

    private func position() {
        let size = panel.frame.size
        let origin: NSPoint
        let mode: String
        if let rect = lastCaretRect, let p = Self.appKitCaretBottomLeft(forAXRect: rect) {
            // Start the ghost just after the caret, baseline-aligned to the line.
            origin = NSPoint(x: p.x, y: p.y)
            mode = "caret"
        } else {
            let m = NSEvent.mouseLocation
            origin = NSPoint(x: m.x + 12, y: m.y - size.height - 4)
            mode = "mouse"
        }
        let placed = Self.clampOnScreen(origin: origin, size: size)
        panel.setFrameOrigin(placed)

        let caretStr = lastCaretRect.map { "(\(Int($0.minX)),\(Int($0.minY)) \(Int($0.width))x\(Int($0.height)))" } ?? "nil"
        Self.writeDebug("mode=\(mode) caretAX=\(caretStr) panelAppKit=(\(Int(placed.x)),\(Int(placed.y))) screenH=\(Int(Self.primaryScreenHeight() ?? 0))")
    }

    private static func writeDebug(_ line: String) {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Cue", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? (line + "\n").write(to: dir.appendingPathComponent("overlay.txt"),
                                 atomically: true, encoding: .utf8)
    }

    /// Convert an AX caret rect (top-left origin, global) to the AppKit
    /// bottom-left point at the caret's trailing-bottom corner.
    static func appKitCaretBottomLeft(forAXRect rect: CGRect) -> NSPoint? {
        guard let primaryHeight = primaryScreenHeight() else { return nil }
        let x = rect.maxX
        let y = primaryHeight - rect.maxY
        return NSPoint(x: x, y: y)
    }

    /// Height of the primary screen (the one anchored at AppKit origin 0,0),
    /// which defines the flip between AX top-left and AppKit bottom-left space.
    private static func primaryScreenHeight() -> CGFloat? {
        if let primary = NSScreen.screens.first(where: { $0.frame.origin == .zero }) {
            return primary.frame.height
        }
        return NSScreen.main?.frame.height
    }

    private static func clampOnScreen(origin: NSPoint, size: NSSize) -> NSPoint {
        let screen = NSScreen.screens.first { $0.frame.contains(origin) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return origin }
        var x = origin.x
        var y = origin.y
        if x + size.width > visible.maxX { x = visible.maxX - size.width }
        if x < visible.minX { x = visible.minX }
        if y < visible.minY { y = visible.minY }
        if y + size.height > visible.maxY { y = visible.maxY - size.height }
        return NSPoint(x: x, y: y)
    }

    // MARK: - Debug

    /// Show a suggestion at a fixed AppKit point — used by the overlay demo to
    /// visually verify rendering without the capture pipeline.
    func debugShow(_ text: String, atAppKitPoint point: NSPoint, lineHeight: CGFloat = 22) {
        lastCaretRect = nil
        lastLineHeight = lineHeight
        render(text)
        panel.setFrameOrigin(Self.clampOnScreen(origin: point, size: panel.frame.size))
        panel.orderFrontRegardless()
        isVisible = true
    }

    /// Programmatic evidence the panel is live and on-screen (the window server
    /// assigns a positive `windowNumber` only once it accepts the window).
    func debugDiagnostics() -> String {
        let f = panel.frame
        let onScreen = NSScreen.screens.contains { $0.frame.intersects(f) }
        return """
        panel.isVisible=\(panel.isVisible) windowNumber=\(panel.windowNumber) \
        frame=(\(Int(f.minX)),\(Int(f.minY)) \(Int(f.width))x\(Int(f.height))) \
        intersectsScreen=\(onScreen) text="\(currentSuggestion)"
        """
    }
}
