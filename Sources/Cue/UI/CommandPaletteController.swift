import AppKit
import SwiftUI

/// Hosts the unified command palette (⌃⌥Space) — a Spotlight-style launcher that
/// shows the current suggestion, rewrite actions, dictation, and a free "Ask AI"
/// prompt. Always correctly positioned (screen-centered), which sidesteps the
/// caret-position problem in apps that don't expose it.
final class CommandPaletteController {

    let model = CommandPaletteModel()
    private var panel: NSPanel?
    private(set) var isOpen = false

    func show(items: [CommandItem],
              onRun: @escaping (CommandItem) -> Void,
              onCancel: @escaping () -> Void) {
        model.query = ""
        model.baseItems = items
        model.selected = 0
        model.busy = false
        model.status = nil
        model.onRun = onRun
        model.onCancel = { [weak self] in onCancel(); self?.close() }

        if panel == nil { build() }
        position()
        NSApp.activate(ignoringOtherApps: true)
        fadeIn()
        isOpen = true
    }

    private func fadeIn() {
        guard let panel else { return }
        let target = panel.frame
        panel.alphaValue = 0
        panel.setFrame(target.offsetBy(dx: 0, dy: -8), display: false)
        panel.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
            panel.animator().setFrame(target, display: true)
        }
    }

    func setBusy(_ busy: Bool) { model.busy = busy }
    func setStatus(_ status: String?) { model.status = status; model.busy = false }

    func close() {
        panel?.orderOut(nil)
        isOpen = false
    }

    private func build() {
        let hosting = NSHostingController(rootView: CommandPaletteView(model: model))
        let panel = NSPanel(contentViewController: hosting)
        panel.styleMask = [.titled, .fullSizeContentView]
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.level = .modalPanel
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .clear
        panel.standardWindowButton(.closeButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        self.panel = panel
    }

    private func position() {
        guard let panel else { return }
        panel.layoutIfNeeded()
        let size = panel.frame.size
        let screen = (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main)?.visibleFrame ?? .zero
        // A little above center, Spotlight-style.
        let origin = NSPoint(x: screen.midX - size.width / 2,
                             y: screen.midY + screen.height * 0.12 - size.height / 2)
        panel.setFrameOrigin(origin)
    }
}
