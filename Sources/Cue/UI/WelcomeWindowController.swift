import AppKit
import SwiftUI

/// Hosts the first-run welcome flow (sign in → onboarding) in a proper,
/// Dock-visible window. Switches the app to a regular app while shown, and back
/// to the menu-bar accessory whenever the window closes — including via the red
/// close button, not just the "Start using Cue" action.
final class WelcomeWindowController {

    private var window: NSWindow?
    private var closeObserver: NSObjectProtocol?
    private let permissions: PermissionsManager
    var onFinish: () -> Void = {}

    init(permissions: PermissionsManager) {
        self.permissions = permissions
    }

    func show() {
        if window == nil { build() }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private func build() {
        let model = WelcomeModel(permissions: permissions)
        model.onFinish = { [weak self] in self?.window?.close() }   // triggers teardown via willClose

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

        // Any close path (red button or "Start using Cue") reverts to accessory
        // and clears the window so the next open builds a fresh flow.
        closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak self] _ in self?.teardown() }
    }

    private func teardown() {
        NSApp.setActivationPolicy(.accessory)
        if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
        closeObserver = nil
        window = nil
        onFinish()
    }
}
