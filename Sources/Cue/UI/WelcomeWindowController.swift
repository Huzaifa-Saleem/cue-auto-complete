import AppKit
import SwiftUI

/// Hosts the first-run welcome flow (sign in → onboarding) in a proper,
/// Dock-visible window. Switches the app to a regular app while shown, and back
/// to the menu-bar accessory when finished.
final class WelcomeWindowController {

    private var window: NSWindow?
    private let permissions: PermissionsManager
    var onFinish: () -> Void = {}

    init(permissions: PermissionsManager) {
        self.permissions = permissions
    }

    func show() {
        if let window {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }

        let model = WelcomeModel(permissions: permissions)
        model.onFinish = { [weak self] in self?.finish() }

        let hosting = NSHostingController(rootView: WelcomeFlowView(model: model))
        let window = NSWindow(contentViewController: hosting)
        window.styleMask = [.titled, .fullSizeContentView, .closable]
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.isReleasedWhenClosed = false
        window.center()
        self.window = window

        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func finish() {
        window?.close()
        window = nil
        NSApp.setActivationPolicy(.accessory)
        onFinish()
    }
}
