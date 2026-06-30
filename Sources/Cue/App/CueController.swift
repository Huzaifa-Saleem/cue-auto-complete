import AppKit
import Combine

/// The app's orchestrator. Owns the input-capture stack (permissions, keystroke
/// tap, accessibility reader), the completion engine, the overlay, the text
/// injector, and the menu-bar UI — and wires them into the end-to-end pipeline:
///
///   type → (debounce) read focused context → request completion →
///   show ghost text → Tab to accept (inject) / Esc or edit to dismiss.
///
/// Settings live in `AppSettings`; this controller observes them and applies the
/// side effects (start/stop the tap, swap providers, retune debounce).
final class CueController {

    private let settings = AppSettings.shared
    private var cancellables = Set<AnyCancellable>()

    let permissions = PermissionsManager()
    private let reader = AccessibilityReader()
    private let monitor = InputMonitor()
    private let debouncer = Debouncer(interval: 0.18)
    private let overlay = OverlayController()
    private let injector = TextInjector()
    private let screenContext = ScreenContextManager()
    private let engine: CompletionEngine
    private let openAIProvider: OpenAIProvider
    private let localProvider = LocalProvider()

    private var menuBar: MenuBarController!
    private var settingsWindow: SettingsWindowController?
    private var permissionTimer: Timer?

    // Suggestion state.
    private var suggestionVisible = false
    private var currentSuggestion = ""

    // Convenience accessors for the menu.
    var isEnabled: Bool { settings.isEnabled }
    var engineChoice: EngineChoice { settings.engine }
    var localEngineAvailability: LocalProvider.Availability { LocalProvider.availability }

    init() {
        openAIProvider = OpenAIProvider(
            model: settings.model,
            apiKey: { AppSettings.shared.effectiveAPIKey }
        )

        // Fall back to OpenAI if "local" was chosen but isn't available.
        if settings.engine == .local && !LocalProvider.isAvailable {
            settings.engine = .openai
        }

        engine = CompletionEngine(provider: openAIProvider)
        engine.provider = (settings.engine == .local) ? localProvider : openAIProvider
        debouncer.interval = settings.debounceMs / 1000

        monitor.onKeyDown = { [weak self] event in
            self?.handleKeyDown(event) ?? false
        }

        menuBar = MenuBarController(controller: self)
        observeSettings()
        applyState()
        startPermissionWatch()

        if settings.engine == .local { localProvider.prewarm() }

        if !permissions.hasAccessibility { permissions.requestAccessibility() }
        if !permissions.hasInputMonitoring { permissions.requestInputMonitoring() }

        // First-run onboarding: open Settings so the user can grant permissions
        // and add an API key.
        let launchedKey = "CueHasLaunchedBefore"
        if !UserDefaults.standard.bool(forKey: launchedKey) {
            UserDefaults.standard.set(true, forKey: launchedKey)
            DispatchQueue.main.async { [weak self] in self?.openSettings() }
        }
    }

    // MARK: - Settings observation

    private func observeSettings() {
        settings.$isEnabled
            .dropFirst()
            .sink { [weak self] _ in self?.applyState(); self?.menuBar.refresh() }
            .store(in: &cancellables)

        settings.$engine
            .dropFirst()
            .sink { [weak self] choice in self?.applyEngine(choice) }
            .store(in: &cancellables)

        settings.$model
            .dropFirst()
            .sink { [weak self] model in self?.openAIProvider.model = model }
            .store(in: &cancellables)

        settings.$debounceMs
            .dropFirst()
            .sink { [weak self] ms in self?.debouncer.interval = ms / 1000 }
            .store(in: &cancellables)
    }

    private func applyEngine(_ choice: EngineChoice) {
        if choice == .local && !LocalProvider.isAvailable {
            settings.engine = .openai
            return
        }
        engine.cancel()
        engine.provider = (choice == .local) ? localProvider : openAIProvider
        if choice == .local { localProvider.prewarm() }
        dismissSuggestion()
        menuBar.refresh()
    }

    // MARK: - Menu actions (forwarded to settings)

    func toggleEnabled() { settings.isEnabled.toggle() }
    func setEnabled(_ on: Bool) { settings.isEnabled = on }
    func setEngine(_ choice: EngineChoice) { settings.engine = choice }

    func openSettings() {
        if settingsWindow == nil {
            settingsWindow = SettingsWindowController(controller: self)
        }
        settingsWindow?.show()
    }

    // MARK: - Capture lifecycle

    private func applyState() {
        if settings.isEnabled {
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

    private func startPermissionWatch() {
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.settings.isEnabled && !self.monitor.isRunning {
                self.monitor.start()
            }
            self.menuBar.refresh()
        }
    }

    // MARK: - Keystroke handling

    /// Called from the event tap for every keyDown. Returns true to swallow the
    /// event. Must be fast — no AX/network work here.
    private func handleKeyDown(_ event: InputMonitor.KeyEvent) -> Bool {
        let mods = event.flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift])

        // Global toggle hotkey (⌃⌥Space) works whether enabled or paused.
        if settings.toggleHotkeyEnabled, event.keyCode == KeyCode.space,
           mods == [.maskControl, .maskAlternate] {
            toggleEnabled()
            return true
        }

        guard settings.isEnabled else { return false }

        if suggestionVisible {
            if event.keyCode == KeyCode.tab && mods.isEmpty {
                // Only consume Tab if we can actually inject; otherwise let it
                // pass through so the user's Tab isn't silently eaten.
                if injector.canInject {
                    acceptSuggestion()
                    return true             // consume Tab
                }
                dismissSuggestion()
                return false
            }
            if event.keyCode == KeyCode.escape {
                dismissSuggestion()
                return true                 // consume Esc
            }
            // Type-through: if the user typed the start of the suggestion, shrink
            // it instead of dismissing — accept word-by-word with no new request.
            if mods.subtracting(.maskShift).isEmpty,
               let typed = event.characters, !typed.isEmpty,
               let remainder = PrefixAccept.remainder(suggestion: currentSuggestion, typed: typed) {
                if remainder.isEmpty {
                    dismissSuggestion()
                } else {
                    currentSuggestion = remainder
                    reanchor(remainder)
                }
                return false                // let the typed character through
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
        guard settings.isEnabled else { return }
        guard let state = reader.readFocusedText() else {
            dismissSuggestion()
            return
        }
        // Respect per-app exclusions (e.g. password managers).
        if settings.isExcluded(state.bundleID) {
            dismissSuggestion()
            return
        }
        var context = CompletionContext(state: state)
        guard !context.isEmpty, !context.caretSplitsWord else {
            dismissSuggestion()
            return
        }

        // Optional, opt-in screen context (non-blocking; uses cached OCR text).
        if settings.useScreenContext {
            context.screenContext = screenContext.recentText()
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

    /// After the user types a character into a suggestion, update the text now
    /// and re-anchor at the moved caret on the next runloop (once the app has
    /// inserted the character). No completion request is made.
    private func reanchor(_ text: String) {
        overlay.update(text)
        DispatchQueue.main.async { [weak self] in
            guard let self, self.suggestionVisible, self.currentSuggestion == text else { return }
            guard let state = self.reader.readFocusedText() else { return }
            let caret = CompletionContext(state: state).caretScreenRect
            self.overlay.show(text, atCaretRect: caret)
        }
    }
}
