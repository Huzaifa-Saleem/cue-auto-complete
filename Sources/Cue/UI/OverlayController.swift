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

    /// How the overlay is positioned.
    enum Anchor {
        /// A real caret rectangle in AX (top-left) screen coords — inline.
        case caretRect(CGRect)
        /// A screen point in AppKit (bottom-left) coords, e.g. the last click.
        /// The suggestion is shown just below-left of it.
        case appKitPoint(NSPoint)
        /// No positional info — near the mouse.
        case mouse
    }

    private var lastAnchor: Anchor = .mouse
    private var lastLineHeight: CGFloat?

    // MARK: - Public API

    func show(_ suggestion: String, anchor: Anchor, lineHeight: CGFloat? = nil) {
        lastAnchor = anchor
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
        var height = lastLineHeight
        if case .caretRect(let r) = lastAnchor { height = r.height }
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
        var origin: NSPoint
        let mode: String
        switch lastAnchor {
        case .caretRect(let rect):
            if let p = Self.appKitCaretBottomLeft(forAXRect: rect) {
                origin = p                      // inline: just after the caret
                mode = "caret"
            } else {
                origin = Self.mouseOrigin(size)
                mode = "mouse(nocaret)"
            }
        case .appKitPoint(let p):
            // Show just below-left of the click, so it doesn't overlap typed text.
            origin = NSPoint(x: p.x, y: p.y - 6 - size.height)
            mode = "click"
        case .mouse:
            origin = Self.mouseOrigin(size)
            mode = "mouse"
        }
        let placed = Self.clampOnScreen(origin: origin, size: size)
        panel.setFrameOrigin(placed)
        Self.writeDebug("mode=\(mode) panelAppKit=(\(Int(placed.x)),\(Int(placed.y))) size=\(Int(size.width))x\(Int(size.height))")
    }

    private static func mouseOrigin(_ size: NSSize) -> NSPoint {
        let m = NSEvent.mouseLocation
        return NSPoint(x: m.x + 12, y: m.y - size.height - 4)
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
        lastAnchor = .mouse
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
