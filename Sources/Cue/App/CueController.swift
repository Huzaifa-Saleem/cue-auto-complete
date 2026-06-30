import AppKit

/// The app's orchestrator. Owns global state (enabled/paused), the input-capture
/// stack (permissions, keystroke tap, accessibility reader), the completion
/// engine, the overlay, the text injector, and the menu-bar UI — and wires them
/// into the end-to-end pipeline:
///
///   type → (debounce) read focused context → request completion →
///   show ghost text → Tab to accept (inject) / Esc or edit to dismiss.
final class CueController {

    private let enabledDefaultsKey = "CueSuggestionsEnabled"
    private let engineDefaultsKey = "CueEngineChoice"
    private(set) var isEnabled: Bool

    /// Which completion backend to use.
    enum EngineChoice: String {
        case openai
        case local
    }
    private(set) var engineChoice: EngineChoice

    let permissions = PermissionsManager()
    private let reader = AccessibilityReader()
    private let monitor = InputMonitor()
    private let debouncer = Debouncer(interval: 0.18)
    private let overlay = OverlayController()
    private let injector = TextInjector()
    private let engine: CompletionEngine
    private let openAIProvider: OpenAIProvider
    private let localProvider = LocalProvider()

    private var menuBar: MenuBarController!
    private var permissionTimer: Timer?

    // Suggestion state.
    private var suggestionVisible = false
    private var currentSuggestion = ""

    init() {
        if UserDefaults.standard.object(forKey: enabledDefaultsKey) == nil {
            UserDefaults.standard.set(true, forKey: enabledDefaultsKey)
        }
        isEnabled = UserDefaults.standard.bool(forKey: enabledDefaultsKey)

        openAIProvider = OpenAIProvider(apiKey: Self.openAIKey)

        // Resolve the saved engine choice, defaulting to OpenAI. Fall back to
        // OpenAI if "local" was chosen but Apple Intelligence isn't available.
        var choice = UserDefaults.standard.string(forKey: engineDefaultsKey)
            .flatMap(EngineChoice.init) ?? .openai
        if choice == .local && !LocalProvider.isAvailable { choice = .openai }
        engineChoice = choice

        engine = CompletionEngine(provider: openAIProvider)
        engine.provider = (choice == .local) ? localProvider : openAIProvider

        monitor.onKeyDown = { [weak self] event in
            self?.handleKeyDown(event) ?? false
        }

        menuBar = MenuBarController(controller: self)
        applyState()
        startPermissionWatch()

        if choice == .local { localProvider.prewarm() }

        if !permissions.hasAccessibility { permissions.requestAccessibility() }
        if !permissions.hasInputMonitoring { permissions.requestInputMonitoring() }
    }

    // MARK: - Engine choice

    /// Whether the on-device engine can be selected right now.
    var localEngineAvailability: LocalProvider.Availability { LocalProvider.availability }

    func setEngine(_ choice: EngineChoice) {
        if choice == .local && !LocalProvider.isAvailable { return }
        guard choice != engineChoice else { return }
        engineChoice = choice
        UserDefaults.standard.set(choice.rawValue, forKey: engineDefaultsKey)
        engine.cancel()
        engine.provider = (choice == .local) ? localProvider : openAIProvider
        if choice == .local { localProvider.prewarm() }
        dismissSuggestion()
        menuBar.refresh()
    }

    /// Resolve the OpenAI key from the environment first (handy for dev), then
    /// the Keychain.
    static func openAIKey() -> String? {
        if let env = ProcessInfo.processInfo.environment["OPENAI_API_KEY"], !env.isEmpty {
            return env
        }
        return KeychainStore.get(account: KeychainStore.openAIKeyAccount)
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
            // Active tap (so we can swallow Tab/Esc); gated by Accessibility on
            // macOS 26. `start()` returns false if the tap can't be created, and
            // the watch timer retries once permission is granted.
            monitor.start()
        } else {
            monitor.stop()
            debouncer.cancel()
            dismissSuggestion()
        }
    }

    // MARK: - Permission watch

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
    /// event. Must be fast — no AX/network work here.
    private func handleKeyDown(_ event: InputMonitor.KeyEvent) -> Bool {
        guard isEnabled else { return false }

        let mods = event.flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift])

        if suggestionVisible {
            if event.keyCode == KeyCode.tab && mods.isEmpty {
                acceptSuggestion()
                return true                 // consume Tab
            }
            if event.keyCode == KeyCode.escape {
                dismissSuggestion()
                return true                 // consume Esc
            }
            // Any other key makes the current suggestion stale.
            dismissSuggestion()
        }

        // Command/Control chords are shortcuts, not typing.
        if event.flags.contains(.maskCommand) || event.flags.contains(.maskControl) {
            return false
        }

        debouncer.call { [weak self] in self?.captureAndComplete() }
        return false
    }

    private func acceptSuggestion() {
        let text = currentSuggestion
        dismissSuggestion()
        injector.insert(text)
    }

    private func dismissSuggestion() {
        engine.cancel()
        if suggestionVisible {
            overlay.hide()
        }
        suggestionVisible = false
        currentSuggestion = ""
    }

    // MARK: - Capture → complete → present

    private func captureAndComplete() {
        guard isEnabled else { return }
        guard let state = reader.readFocusedText() else {
            dismissSuggestion()
            return
        }
        let context = CompletionContext(state: state)
        guard !context.isEmpty else {
            dismissSuggestion()
            return
        }

        let caret = context.caretScreenRect
        engine.complete(
            context,
            onUpdate: { [weak self] partial in
                self?.present(partial, caret: caret)
            },
            onComplete: { [weak self] final in
                if let final, !final.isEmpty {
                    self?.present(final, caret: caret)
                } else {
                    self?.dismissSuggestion()
                }
            }
        )
    }

    private func present(_ suggestion: String, caret: CGRect?) {
        guard !suggestion.isEmpty else { return }
        currentSuggestion = suggestion
        suggestionVisible = true
        overlay.show(suggestion, atCaretRect: caret)
    }
}
