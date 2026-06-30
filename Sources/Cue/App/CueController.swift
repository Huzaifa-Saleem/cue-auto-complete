import AppKit

/// The app's orchestrator. Owns global state (enabled/paused), the input-capture
/// stack (permissions, keystroke tap, accessibility reader), and the menu-bar UI,
/// and wires them together.
///
/// In Phase 2 the pipeline ends by logging the captured context. Later phases
/// replace that endpoint with: request a completion → render the overlay →
/// accept on Tab → inject text.
final class CueController {

    private let enabledDefaultsKey = "CueSuggestionsEnabled"
    private(set) var isEnabled: Bool

    let permissions = PermissionsManager()
    private let reader = AccessibilityReader()
    private let monitor = InputMonitor()
    private let debouncer = Debouncer(interval: 0.18)

    private var menuBar: MenuBarController!
    private var permissionTimer: Timer?

    init() {
        if UserDefaults.standard.object(forKey: enabledDefaultsKey) == nil {
            UserDefaults.standard.set(true, forKey: enabledDefaultsKey)
        }
        isEnabled = UserDefaults.standard.bool(forKey: enabledDefaultsKey)

        monitor.onKeyDown = { [weak self] event in
            self?.handleKeyDown(event) ?? false
        }

        menuBar = MenuBarController(controller: self)
        applyState()
        startPermissionWatch()

        // Nudge the system permission prompts on first launch.
        if !permissions.hasAccessibility { permissions.requestAccessibility() }
        if !permissions.hasInputMonitoring { permissions.requestInputMonitoring() }
    }

    // MARK: - Enable / pause

    func setEnabled(_ on: Bool) {
        guard on != isEnabled else { return }
        isEnabled = on
        UserDefaults.standard.set(on, forKey: enabledDefaultsKey)
        applyState()
        menuBar.refresh()
    }

    func toggleEnabled() {
        setEnabled(!isEnabled)
    }

    private func applyState() {
        if isEnabled {
            // We use an active tap (so we can later swallow Tab/Esc), which is
            // gated by Accessibility on macOS 26. Rather than guess which TCC
            // permission applies across OS versions, just try: `start()` returns
            // false if the tap can't be created, and the watch timer retries.
            monitor.start()
        } else {
            monitor.stop()
            debouncer.cancel()
        }
    }

    // MARK: - Permission watch

    /// Permissions are granted out-of-process (System Settings). Poll so we can
    /// install the tap and refresh the menu the moment access is granted.
    private func startPermissionWatch() {
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.isEnabled && !self.monitor.isRunning {
                self.monitor.start()
            }
            self.menuBar.refresh()
        }
    }

    // MARK: - Keystroke handling

    /// Called from the event tap for every keyDown. Returns true to swallow the
    /// event (unused in Phase 2). Must be fast — no AX/network work here.
    private func handleKeyDown(_ event: InputMonitor.KeyEvent) -> Bool {
        guard isEnabled else { return false }
        // Command/Control chords are shortcuts, not typing — ignore them.
        if event.flags.contains(.maskCommand) || event.flags.contains(.maskControl) {
            return false
        }
        debouncer.call { [weak self] in self?.captureContext() }
        return false
    }

    private func captureContext() {
        guard let state = reader.readFocusedText() else {
            Log.debug("capture", "no focused editable text")
            return
        }
        let context = CompletionContext(state: state)
        guard !context.isEmpty else { return }

        let before = context.textBeforeCaret.suffix(60).replacingOccurrences(of: "\n", with: "⏎")
        let rect = context.caretScreenRect
            .map { "(\(Int($0.minX)),\(Int($0.minY)) \(Int($0.width))x\(Int($0.height)))" } ?? "nil"
        Log.capture.debug("captured focus context")
        Log.debug("capture", "app=\(context.appBundleID ?? "?") role=\(context.elementRole) caret=\(rect) before=…\(before)")

        // Phase 4: request a completion and present the overlay here.
    }
}
