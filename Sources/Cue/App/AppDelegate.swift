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

        // Completion smoke test (exercises the engine + OpenAI provider):
        //   OPENAI_API_KEY=… CUE_COMPLETE_TEST="The quick brown" ./…/Cue
        if let prompt = ProcessInfo.processInfo.environment["CUE_COMPLETE_TEST"] {
            runCompletionTest(prompt: prompt)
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

    private var testEngine: CompletionEngine?

    private func runCompletionTest(prompt: String) {
        let useLocal = ProcessInfo.processInfo.environment["CUE_ENGINE"] == "local"
        let provider: CompletionProvider = useLocal
            ? LocalProvider()
            : OpenAIProvider(apiKey: CueController.openAIKey)
        FileHandle.standardError.write(Data(
            "COMPLETE_TEST engine=\(provider.displayName) localAvailable=\(LocalProvider.availability)\n".utf8))
        let engine = CompletionEngine(provider: provider)
        testEngine = engine
        let context = CompletionContext(
            state: FocusedTextState(
                value: prompt,
                selectedRange: CFRange(location: prompt.utf16.count, length: 0),
                caretRect: nil,
                role: "AXTextField",
                bundleID: "test"
            )
        )
        func emit(_ s: String) { FileHandle.standardError.write(Data((s + "\n").utf8)) }
        emit("COMPLETE_TEST prompt=\"\(prompt)\"")
        engine.complete(
            context,
            onUpdate: { emit("COMPLETE_TEST partial=\"\($0)\"") },
            onComplete: { final in
                emit("COMPLETE_TEST final=\"\(final ?? "<nil>")\"")
                NSApp.terminate(nil)
            }
        )
        // Safety timeout.
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { NSApp.terminate(nil) }
    }
}
