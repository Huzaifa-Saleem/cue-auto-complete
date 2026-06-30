import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: CueController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // The controller owns global state, input capture, and the menu-bar UI.
        controller = CueController()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Menu-bar app: closing a settings window should not quit the app.
        false
    }
}
