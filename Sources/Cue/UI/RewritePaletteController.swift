import AppKit
import SwiftUI

/// Hosts the rewrite palette in a floating, key-able panel positioned near the
/// user's cursor. Activating Cue to receive keyboard/clicks is fine — the target
/// app keeps its text selection while unfocused.
final class RewritePaletteController {

    let model = RewritePaletteModel()
    private var panel: NSPanel?

    func show(preview: String, near point: NSPoint?,
              onPick: @escaping (RewriteAction) -> Void,
              onCancel: @escaping () -> Void) {
        model.preview = preview
        model.state = .actions
        model.onPick = onPick
        model.onCancel = { [weak self] in onCancel(); self?.close() }

        if panel == nil { build() }
        position(near: point)
        NSApp.activate(ignoringOtherApps: true)
        panel?.makeKeyAndOrderFront(nil)
    }

    func setLoading(_ action: RewriteAction) { model.state = .loading(action) }
    func setError(_ message: String) { model.state = .error(message) }

    func close() {
        panel?.orderOut(nil)
    }

    private func build() {
        let hosting = NSHostingController(rootView: RewritePaletteView(model: model))
        let panel = NSPanel(contentViewController: hosting)
        panel.styleMask = [.titled, .fullSizeContentView]
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .clear
        panel.standardWindowButton(.closeButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        self.panel = panel
    }

    private func position(near point: NSPoint?) {
        guard let panel else { return }
        panel.layoutIfNeeded()
        let size = panel.frame.size
        let anchor = point ?? NSEvent.mouseLocation
        var origin = NSPoint(x: anchor.x - size.width / 2, y: anchor.y - size.height - 12)
        let screen = NSScreen.screens.first { $0.frame.contains(anchor) } ?? NSScreen.main
        if let visible = screen?.visibleFrame {
            origin.x = min(max(origin.x, visible.minX + 8), visible.maxX - size.width - 8)
            origin.y = min(max(origin.y, visible.minY + 8), visible.maxY - size.height - 8)
        }
        panel.setFrameOrigin(origin)
    }
}
