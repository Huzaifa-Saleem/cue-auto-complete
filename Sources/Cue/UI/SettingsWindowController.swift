import AppKit
import SwiftUI

/// Hosts the SwiftUI `SettingsView` in a standard titled window. Because Cue is
/// an accessory app, it activates itself when showing settings so the window can
/// take keyboard focus.
final class SettingsWindowController {

    private var window: NSWindow?
    private weak var controller: CueController?

    init(controller: CueController) {
        self.controller = controller
    }

    func show() {
        if window == nil { build() }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.center()
    }

    private func build() {
        let view = SettingsView(
            settings: .shared,
            permissions: controller?.permissions ?? PermissionsManager(),
            localAvailability: { LocalProvider.availability }
        )
        let hosting = NSHostingController(rootView: view)
        let win = NSWindow(contentViewController: hosting)
        win.title = "\(AppInfo.name) Settings"
        win.styleMask = [.titled, .closable, .miniaturizable]
        win.isReleasedWhenClosed = false
        win.center()
        window = win
    }
}
