import AppKit
import SwiftUI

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

        // Settings window smoke test.
        if ProcessInfo.processInfo.environment["CUE_SETTINGS_DEMO"] != nil {
            runSettingsDemo()
            return
        }

        // Screen-context OCR smoke test.
        if ProcessInfo.processInfo.environment["CUE_OCR_TEST"] != nil {
            runOCRTest()
            return
        }

        // Rewrite smoke test:  CUE_REWRITE_TEST="text::action"
        if let spec = ProcessInfo.processInfo.environment["CUE_REWRITE_TEST"] {
            runRewriteTest(spec: spec)
            return
        }

        // Rewrite palette demo.
        if ProcessInfo.processInfo.environment["CUE_PALETTE_DEMO"] != nil {
            runPaletteDemo()
            return
        }

        // Command palette demo.
        if ProcessInfo.processInfo.environment["CUE_CMD_DEMO"] != nil {
            runCommandDemo()
            return
        }

        // Welcome flow demo.
        if ProcessInfo.processInfo.environment["CUE_WELCOME_DEMO"] != nil {
            runWelcomeDemo()
            return
        }

        // A menu-bar (accessory) app has no menu bar, but NSApplication still
        // routes main-menu key equivalents to the key window — without this,
        // Cmd-C/V/X/A don't work in the settings text fields.
        installEditMenu()

        // The controller owns global state, input capture, and the menu-bar UI.
        controller = CueController()
    }

    private func installEditMenu() {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit \(AppInfo.name)",
                        action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let editItem = NSMenuItem()
        mainMenu.addItem(editItem)
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu

        NSApp.mainMenu = mainMenu
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Menu-bar app: closing a settings window should not quit the app.
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        // Re-opening the app (double-click, or `open Cue.app`) shows Settings.
        controller?.openSettings()
        return true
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

    private var settingsDemoWindow: NSWindow?

    private func runSettingsDemo() {
        let view = SettingsView(
            settings: .shared,
            permissions: PermissionsManager(),
            localAvailability: { LocalProvider.availability }
        )
        let win = NSWindow(contentViewController: NSHostingController(rootView: view))
        win.title = "\(AppInfo.name) Settings"
        win.styleMask = [.titled, .closable]
        settingsDemoWindow = win
        NSApp.activate(ignoringOtherApps: true)
        win.center()
        win.makeKeyAndOrderFront(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            FileHandle.standardError.write(Data(
                "SETTINGS_DEMO window=\(win.windowNumber) visible=\(win.isVisible) size=\(Int(win.frame.width))x\(Int(win.frame.height))\n".utf8))
            NSApp.terminate(nil)
        }
    }

    private var screenContextTest: ScreenContextManager?

    private func runOCRTest() {
        func emit(_ s: String) { FileHandle.standardError.write(Data((s + "\n").utf8)) }
        emit("OCR_TEST screenRecordingPermission=\(ScreenContextManager.hasPermission)")
        let manager = ScreenContextManager()
        screenContextTest = manager
        // First call returns nil but kicks off the async capture+OCR.
        _ = manager.recentText()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            let text = manager.recentText() ?? ""
            emit("OCR_TEST recognizedChars=\(text.count)")
            emit("OCR_TEST sample=\"\(text.prefix(160).replacingOccurrences(of: "\n", with: " "))\"")
            NSApp.terminate(nil)
        }
    }

    private var rewriteTestService: RewriteService?
    private var paletteDemo: RewritePaletteController?

    private func runRewriteTest(spec: String) {
        func emit(_ s: String) { FileHandle.standardError.write(Data((s + "\n").utf8)) }
        let parts = spec.components(separatedBy: "::")
        let text = parts.first ?? spec
        let action = RewriteAction(rawValue: parts.count > 1 ? parts[1] : "improve") ?? .improve
        let service = RewriteService(apiKey: { AppSettings.shared.effectiveAPIKey },
                                     model: { AppSettings.shared.rewriteModel })
        rewriteTestService = service
        emit("REWRITE_TEST action=\(action.rawValue) model=\(AppSettings.shared.rewriteModel) in=\"\(text)\"")
        Task {
            do {
                let out = try await service.rewrite(text, action: action)
                emit("REWRITE_TEST out=\"\(out)\"")
            } catch {
                emit("REWRITE_TEST error=\"\(error.localizedDescription)\"")
            }
            await MainActor.run { NSApp.terminate(nil) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 40) { NSApp.terminate(nil) }
    }

    private func runPaletteDemo() {
        let palette = RewritePaletteController()
        paletteDemo = palette
        palette.show(preview: "hey can u send me the report when your free thanks",
                     near: nil, onPick: { _ in }, onCancel: {})
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            FileHandle.standardError.write(Data("PALETTE_DEMO shown=\(palette.model.state == .actions)\n".utf8))
            NSApp.terminate(nil)
        }
    }

    private var welcomeDemo: WelcomeWindowController?

    private func runWelcomeDemo() {
        let controller = WelcomeWindowController(permissions: PermissionsManager())
        welcomeDemo = controller
        controller.show()
        let seconds = ProcessInfo.processInfo.environment["CUE_WELCOME_HOLD"].flatMap(Double.init) ?? 0.8
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            let win = NSApp.windows.first { $0.isVisible && $0.frame.width > 400 }
            FileHandle.standardError.write(Data("WELCOME_DEMO window=\(win?.windowNumber ?? -1) size=\(win.map { "\(Int($0.frame.width))x\(Int($0.frame.height))" } ?? "?")\n".utf8))
            if ProcessInfo.processInfo.environment["CUE_WELCOME_HOLD"] == nil { NSApp.terminate(nil) }
        }
    }

    private var commandDemo: CommandPaletteController?

    private func runCommandDemo() {
        let palette = CommandPaletteController()
        commandDemo = palette
        let items = [
            CommandItem(title: "Insert suggestion", subtitle: "the quick brown fox", icon: "text.cursor", kind: .insertSuggestion("x")),
            CommandItem(title: "Make Professional", subtitle: "Rewrite the selection", icon: "briefcase", kind: .rewrite(.professional)),
            CommandItem(title: "Dictate", subtitle: "Voice-to-text", icon: "mic.fill", kind: .dictate),
            CommandItem(title: "Settings…", subtitle: nil, icon: "gearshape", kind: .settings)
        ]
        palette.show(items: items, onRun: { _ in }, onCancel: {})
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            FileHandle.standardError.write(Data("CMD_DEMO open=\(palette.isOpen) rows=\(palette.model.rows.count)\n".utf8))
            NSApp.terminate(nil)
        }
    }

    private var testEngine: CompletionEngine?

    private func runCompletionTest(prompt: String) {
        let useLocal = ProcessInfo.processInfo.environment["CUE_ENGINE"] == "local"
        let provider: CompletionProvider = useLocal
            ? LocalProvider()
            : OpenAIProvider(model: AppSettings.shared.model,
                             apiKey: { AppSettings.shared.effectiveAPIKey })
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
            },
            onFailure: { error in
                emit("COMPLETE_TEST error=\"\(error.localizedDescription)\"")
                NSApp.terminate(nil)
            }
        )
        // Safety timeout.
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { NSApp.terminate(nil) }
    }
}
