import AppKit
import SwiftUI

/// Hosts the SwiftUI `SettingsView` in a standard titled window.
///
/// Cue normally runs as a menu-bar accessory (no Dock icon). While Settings is
/// open we switch to a regular app so the window behaves like any other app's:
/// it stays open when you switch away, shows in the Dock and Cmd-Tab, and you can
/// return to it. Closing the window reverts to accessory (menu-bar only).
final class SettingsWindowController {

    private var window: NSWindow?
    private var closeObserver: NSObjectProtocol?
    private weak var controller: CueController?

    init(controller: CueController) {
        self.controller = controller
    }

    func show() {
        if window == nil { build() }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private func build() {
        let view = SettingsView(
            settings: .shared,
            permissions: controller?.permissions ?? PermissionsManager(),
            localAvailability: { LocalProvider.availability },
            onReplayOnboarding: { [weak controller] in controller?.showWelcome() }
        )
        let hosting = NSHostingController(rootView: view)
        let win = NSWindow(contentViewController: hosting)
        win.title = "\(AppInfo.name) Settings"
        win.styleMask = [.titled, .closable, .miniaturizable]
        win.isReleasedWhenClosed = false
        win.center()
        window = win

        // When the window closes, drop back to a menu-bar-only app.
        closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: win, queue: .main
        ) { _ in
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
