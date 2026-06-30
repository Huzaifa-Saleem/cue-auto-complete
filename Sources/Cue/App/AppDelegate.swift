import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: CueController?
    private var overlayDemo: OverlayController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Standalone overlay demo for visual verification:
        //   CUE_OVERLAY_DEMO=1 ./dist/Cue.app/Contents/MacOS/Cue
        if ProcessInfo.processInfo.environment["CUE_OVERLAY_DEMO"] != nil {
            runOverlayDemo()
            return
        }

        // The controller owns global state, input capture, and the menu-bar UI.
        controller = CueController()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Menu-bar app: closing a settings window should not quit the app.
        false
    }

    private func runOverlayDemo() {
        let overlay = OverlayController()
        overlayDemo = overlay
        let frame = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        let point = NSPoint(x: frame.midX - 160, y: frame.midY)
        overlay.debugShow("the quick brown fox jumps over the lazy dog",
                          atAppKitPoint: point, lineHeight: 22)
        // Print evidence the panel is on-screen, then exit (for automated checks).
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            FileHandle.standardError.write(Data(("OVERLAY_DEMO " + overlay.debugDiagnostics() + "\n").utf8))
            NSApp.terminate(nil)
        }
    }
}
