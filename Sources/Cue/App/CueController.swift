import AppKit
import Carbon.HIToolbox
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
    private let shadow = ShadowBuffer()
    private let history = SessionHistory()
    private let governor = RequestGovernor()

    // Rewrite / transform feature.
    private let selectionService = SelectionService()
    private let rewriteService = RewriteService(
        apiKey: { AppSettings.shared.effectiveAPIKey },
        model: { AppSettings.shared.rewriteModel }
    )
    private let rewritePalette = RewritePaletteController()
    private let commandPalette = CommandPaletteController()

    // Voice-to-text feature.
    private let voiceService = VoiceService()
    private let dictationHUD = DictationHUD()
    private var isDictating = false

    /// A user-facing "paused" reason (bad key / rate limit), surfaced in the menu.
    var pausedReason: String? { governor.pausedReason }

    private var menuBar: MenuBarController!
    private var settingsWindow: SettingsWindowController?
    private var permissionTimer: Timer?
    private var mouseMonitor: Any?
    // Where/what-app the user last clicked — used to anchor the overlay in apps
    // that don't expose a caret (the click is where their caret is).
    private var lastClickAppKit: NSPoint?
    private var lastClickApp: String?

    // Trigger policy.
    private var policy = TriggerPolicy()
    private var lastAcceptAt = Date.distantPast
    private var lastRequestAt = Date.distantPast

    // Suggestion state.
    private var suggestionVisible = false
    private var currentSuggestion = ""
    private var suggestionComplete = false   // true once the stream has finished
    private var lastDismissed: String?       // the completion the user just rejected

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

        // Reset the keystroke shadow buffer whenever the field could have changed
        // out from under us: switching apps, or clicking somewhere.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.shadow.reset() }
        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self else { return }
            self.lastClickAppKit = NSEvent.mouseLocation
            self.lastClickApp = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
            self.shadow.reset()
        }

        // The OS disables event taps across sleep/wake; recover immediately
        // rather than waiting for the 2s watchdog.
        let wc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            wc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                guard let self, self.needsTap else { return }
                self.monitor.ensureEnabled()
            }
        }

        if settings.engine == .local { localProvider.prewarm() }
        if settings.voiceEnabled {
            voiceService.modelName = settings.whisperModel
            voiceService.prepareModel()
        }

        if !permissions.hasAccessibility { permissions.requestAccessibility() }
        if !permissions.hasInputMonitoring { permissions.requestInputMonitoring() }
        if settings.useScreenContext && !ScreenContextManager.hasPermission {
            ScreenContextManager.requestPermission()
        }

        // First-run onboarding: open Settings so the user can grant permissions
        // and add an API key.
        let launchedKey = "CueHasLaunchedBefore"
        if !UserDefaults.standard.bool(forKey: launchedKey) {
            UserDefaults.standard.set(true, forKey: launchedKey)
            DispatchQueue.main.async { [weak self] in self?.openSettings() }
        }

        let diag = "startup ax=\(permissions.hasAccessibility) im=\(permissions.hasInputMonitoring) "
            + "tap=\(monitor.isRunning) engine=\(settings.engine.rawValue) key=\(settings.hasAPIKey)"
        Log.general.notice("\(diag, privacy: .public)")
        Self.writeDiagnostic(diag)
    }

    /// Write a one-line status to a known file so it can be inspected without the
    /// system log (useful for support/debugging). Off-main via `Diag`.
    private static func writeDiagnostic(_ line: String) {
        Diag.write("diagnostic.txt", line)
    }

    /// Most recent capture outcome, for diagnosing per-app coverage.
    private static func writeCapture(_ line: String) {
        Diag.write("capture.txt", line)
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
            .sink { [weak self] ms in
                self?.policy.wordDebounce = ms / 1000
                self?.policy.boundaryDebounce = min(ms / 1000, 0.10)
            }
            .store(in: &cancellables)

        // The tap must also stay alive (just for the hotkey) when suggestions are
        // paused, so toggling the hotkey re-evaluates whether the tap should run.
        settings.$toggleHotkeyEnabled
            .dropFirst()
            .sink { [weak self] _ in self?.applyState() }
            .store(in: &cancellables)

        // Changing the API key clears a "bad key" breaker.
        settings.$hasAPIKey
            .dropFirst()
            .sink { [weak self] _ in self?.governor.clear(); self?.menuBar.refresh() }
            .store(in: &cancellables)

        // Enabling voice needs the tap running and starts the model download.
        settings.$voiceEnabled
            .dropFirst()
            .sink { [weak self] on in
                guard let self else { return }
                self.applyState()
                if on {
                    self.voiceService.modelName = self.settings.whisperModel
                    self.voiceService.prepareModel()
                }
            }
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

    /// The tap runs whenever suggestions are on OR the global toggle hotkey is on
    /// (so the hotkey can resume from a paused state). When paused, the tap is
    /// effectively a no-op except for the hotkey, since `handleKeyDown` bails on
    /// `!isEnabled` after the hotkey check.
    private var needsTap: Bool {
        settings.isEnabled || settings.toggleHotkeyEnabled || settings.rewriteHotkeyEnabled || settings.voiceEnabled
    }

    private func applyState() {
        if needsTap {
            // Active tap (so we can swallow Tab/Esc); gated by Accessibility on
            // macOS 26. `ensureEnabled()` creates it, or re-enables it if the OS
            // disabled it; the watch timer retries once permission is granted.
            monitor.ensureEnabled()
        } else {
            monitor.stop()
        }
        if !settings.isEnabled {
            debouncer.cancel()
            dismissSuggestion()
        }
    }

    private func startPermissionWatch() {
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.needsTap { self.monitor.ensureEnabled() }
            self.menuBar.refresh()
        }
    }

    // MARK: - Keystroke handling

    /// Called from the event tap for every keyDown. Returns true to swallow the
    /// event. Must be fast — no AX/network work here.
    private func handleKeyDown(_ event: InputMonitor.KeyEvent) -> Bool {
        let mods = event.flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift])

        // Command palette (⌃⌥Space) — the unified launcher.
        if settings.toggleHotkeyEnabled, event.keyCode == KeyCode.space,
           mods == [.maskControl, .maskAlternate] {
            DispatchQueue.main.async { [weak self] in self?.openCommandPalette() }
            return true
        }

        // Rewrite hotkey (⌃⌥K) — capture the selection and show the palette.
        if settings.rewriteHotkeyEnabled, event.keyCode == KeyCode.k,
           mods == [.maskControl, .maskAlternate] {
            DispatchQueue.main.async { [weak self] in self?.beginRewrite() }
            return true
        }

        // Dictation hotkey (⌃⌥D) — toggle voice-to-text.
        if settings.voiceEnabled, event.keyCode == KeyCode.d,
           mods == [.maskControl, .maskAlternate] {
            DispatchQueue.main.async { [weak self] in self?.toggleDictation() }
            return true
        }

        guard settings.isEnabled else { return false }

        // Mirror the keystroke into the shadow buffer (used when the app doesn't
        // expose editable text to Accessibility).
        shadow.apply(keyCode: event.keyCode, characters: event.characters, flags: event.flags)
        // Return commits the current thought to history.
        if event.keyCode == KeyCode.returnKey || event.keyCode == 76 {
            history.flush()
        }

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
                if suggestionComplete { lastDismissed = currentSuggestion }
                dismissSuggestion()
                return true                 // consume Esc
            }
            // Type-through: if the user typed the start of the suggestion, shrink
            // it instead of dismissing — accept word-by-word with no new request.
            // Only once streaming has finished, so a late token can't clobber it.
            if suggestionComplete,
               mods.subtracting(.maskShift).isEmpty,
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
            if suggestionComplete { lastDismissed = currentSuggestion }
            dismissSuggestion()
        }

        // Fast trigger gate (runs in the tap): only request at word/boundary
        // moments with real signal, and enforce accept-cooldown + rate floor.
        let isChord = event.flags.contains(.maskCommand) || event.flags.contains(.maskControl)
        let kind = EditKind.classify(keyCode: event.keyCode, characters: event.characters)
        let now = Date()
        switch policy.decideFast(.init(
            kind: kind, isChord: isChord,
            timeSinceAccept: now.timeIntervalSince(lastAcceptAt),
            timeSinceRequest: now.timeIntervalSince(lastRequestAt))
        ) {
        case .skip:
            debouncer.cancel()           // a real edit followed by a skip cancels stale work
            return false
        case .request(let interval):
            debouncer.interval = interval
            debouncer.call { [weak self] in self?.captureAndComplete() }
            return false
        }
    }

    private func acceptSuggestion() {
        let text = currentSuggestion
        lastAcceptAt = Date()
        lastDismissed = nil
        dismissSuggestion()
        injector.insert(text)
        // Keep the shadow buffer in sync with the injected text.
        shadow.recordInserted(text)
    }

    private func dismissSuggestion() {
        engine.cancel()
        if suggestionVisible {
            overlay.hide()
        }
        suggestionVisible = false
        suggestionComplete = false
        currentSuggestion = ""
    }

    // MARK: - Rewrite / transform

    private func beginRewrite() {
        let targetApp = NSWorkspace.shared.frontmostApplication
        guard let selection = selectionService.capture(),
              !selection.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            Diag.write("rewrite.txt", "no selection — select text first")
            return
        }
        let preview = selection.text.replacingOccurrences(of: "\n", with: " ")
        rewritePalette.show(
            preview: String(preview.prefix(160)),
            near: nil,
            onPick: { [weak self] action in
                self?.performRewrite(selection: selection, action: action, targetApp: targetApp)
            },
            onCancel: {}
        )
    }

    private func performRewrite(selection: SelectionService.Selection, action: RewriteAction,
                                targetApp: NSRunningApplication?) {
        rewritePalette.setLoading(action)
        Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await self.rewriteService.rewrite(selection.text, action: action)
                await MainActor.run {
                    self.rewritePalette.close()
                    self.selectionService.replace(selection, with: result, targetApp: targetApp)
                    Diag.write("rewrite.txt", "ok action=\(action.rawValue) in=\(selection.text.count) out=\(result.count)")
                }
            } catch {
                await MainActor.run {
                    let message = (error as? CueError)?.errorDescription ?? error.localizedDescription
                    self.rewritePalette.setError(message)
                    Diag.write("rewrite.txt", "error=\(message)")
                }
            }
        }
    }

    // MARK: - Command palette

    private func openCommandPalette() {
        let targetApp = NSWorkspace.shared.frontmostApplication
        let selection = selectionService.capture()
        let suggestion = (suggestionVisible && !currentSuggestion.isEmpty) ? currentSuggestion : nil
        dismissSuggestion()   // don't leave inline ghost text behind the palette

        var items: [CommandItem] = []
        if let suggestion {
            items.append(CommandItem(title: "Insert suggestion", subtitle: suggestion,
                                     icon: "text.cursor", kind: .insertSuggestion(suggestion)))
        }
        if let selection, !selection.text.trimmingCharacters(in: .whitespaces).isEmpty {
            for action in RewriteAction.allCases {
                items.append(CommandItem(title: action.title, subtitle: "Rewrite the selection",
                                         icon: action.icon, kind: .rewrite(action)))
            }
        }
        if settings.voiceEnabled {
            items.append(CommandItem(title: "Dictate", subtitle: "Voice-to-text",
                                     icon: "mic.fill", kind: .dictate))
        }
        items.append(CommandItem(title: settings.isEnabled ? "Pause Cue" : "Resume Cue",
                                 subtitle: nil, icon: settings.isEnabled ? "pause.circle" : "play.circle",
                                 kind: .pauseToggle(settings.isEnabled)))
        items.append(CommandItem(title: "Settings…", subtitle: nil, icon: "gearshape", kind: .settings))

        commandPalette.show(items: items, onRun: { [weak self] item in
            self?.runCommand(item, selection: selection, targetApp: targetApp)
        }, onCancel: {})
    }

    private func runCommand(_ item: CommandItem, selection: SelectionService.Selection?,
                            targetApp: NSRunningApplication?) {
        switch item.kind {
        case .insertSuggestion(let text):
            commandPalette.close()
            insertIntoTarget(text, selection: selection, targetApp: targetApp)

        case .rewrite(let action):
            guard let selection, !selection.text.trimmingCharacters(in: .whitespaces).isEmpty else {
                commandPalette.setStatus("Select some text first, then reopen the palette.")
                return
            }
            commandPalette.setBusy(true)
            Task { [weak self] in
                guard let self else { return }
                do {
                    let result = try await self.rewriteService.rewrite(selection.text, action: action)
                    await MainActor.run {
                        self.commandPalette.close()
                        self.selectionService.replace(selection, with: result, targetApp: targetApp)
                    }
                } catch { await self.showPaletteError(error) }
            }

        case .ask(let prompt):
            commandPalette.setBusy(true)
            Task { [weak self] in
                guard let self else { return }
                do {
                    let result = try await self.rewriteService.ask(instruction: prompt, selection: selection?.text)
                    await MainActor.run {
                        self.commandPalette.close()
                        self.insertIntoTarget(result, selection: selection, targetApp: targetApp)
                    }
                } catch { await self.showPaletteError(error) }
            }

        case .dictate:
            commandPalette.close()
            toggleDictation()

        case .pauseToggle:
            commandPalette.close()
            toggleEnabled()

        case .settings:
            commandPalette.close()
            openSettings()
        }
    }

    /// Insert text into the previously-focused app: replace the selection if
    /// there was one, else re-activate and type at the cursor.
    private func insertIntoTarget(_ text: String, selection: SelectionService.Selection?,
                                  targetApp: NSRunningApplication?) {
        if let selection, !selection.text.trimmingCharacters(in: .whitespaces).isEmpty {
            selectionService.replace(selection, with: text, targetApp: targetApp)
        } else {
            targetApp?.activate()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                self?.injector.insert(text)
            }
        }
    }

    @MainActor
    private func showPaletteError(_ error: Error) {
        let message = (error as? CueError)?.errorDescription ?? error.localizedDescription
        commandPalette.setStatus(message)
    }

    // MARK: - Voice-to-text

    private func toggleDictation() {
        if isDictating { finishDictation() } else { startDictation() }
    }

    private func startDictation() {
        Task { @MainActor in
            guard await voiceService.requestPermission() else {
                Diag.write("voice.txt", "microphone permission denied")
                return
            }
            do {
                try voiceService.startRecording()
                isDictating = true
                dictationHUD.show(.listening)
            } catch {
                Diag.write("voice.txt", "record start failed: \(error.localizedDescription)")
            }
        }
    }

    private func finishDictation() {
        guard isDictating else { return }
        isDictating = false
        // First use downloads the model — say so instead of a silent "Transcribing".
        dictationHUD.show(voiceService.isModelReady ? .transcribing : .preparing)
        Task { @MainActor in
            do {
                let text = try await voiceService.stopAndTranscribe()
                if !text.isEmpty {
                    dictationHUD.hide()
                    injector.insert(text)
                    Diag.write("voice.txt", "ok len=\(text.count)")
                } else {
                    dictationHUD.show(.error("Didn’t catch that — try again"))
                    Diag.write("voice.txt", "empty transcription")
                    hideHUDLater()
                }
            } catch {
                dictationHUD.show(.error("Dictation failed — check your connection"))
                Diag.write("voice.txt", "transcribe failed: \(error.localizedDescription)")
                hideHUDLater()
            }
        }
    }

    private func hideHUDLater() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in self?.dictationHUD.hide() }
    }

    // MARK: - Capture → complete → present

    private func captureAndComplete() {
        guard settings.isEnabled else { return }

        // Never operate during password entry.
        if IsSecureEventInputEnabled() {
            Self.writeCapture("result=secure-input")
            dismissSuggestion()
            return
        }

        let state = reader.readFocusedText()
        let app = state?.bundleID ?? NSWorkspace.shared.frontmostApplication?.bundleIdentifier

        // Respect per-app exclusions (e.g. password managers).
        if settings.isExcluded(app) {
            Self.writeCapture("app=\(app ?? "?") result=excluded")
            dismissSuggestion()
            return
        }

        // Prefer Accessibility text; fall back to the keystroke shadow buffer for
        // apps that don't expose editable text (terminals, Electron, some web).
        let axContext = state.map { CompletionContext(state: $0) }
        let axUsable = !(axContext?.isEmpty ?? true)

        var context: CompletionContext
        let source: String
        let rightClear: Bool
        if axUsable, let axContext {
            context = axContext
            source = "ax"
            rightClear = axContext.rightContextIsClear
        } else {
            let before = shadow.textBeforeCaret
            guard !before.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                Self.writeCapture("app=\(app ?? "?") role=\(state?.role ?? "-") axEmpty shadowEmpty result=nothing-to-complete")
                dismissSuggestion()
                return
            }
            let frame = state?.elementFrame ?? reader.focusedWindowFrame()
            context = CompletionContext(
                shadowTextBeforeCaret: before,
                appBundleID: app,
                caretScreenRect: state?.caretRect ?? Self.anchor(fromElementFrame: frame)
            )
            source = "shadow"
            rightClear = shadow.rightContextIsClear
        }

        // Context gate: enough signal, at a clean insertion point, not mid-word.
        let before = context.textBeforeCaret
        let nonWhitespace = before.reduce(0) { $0 + ($1.isWhitespace ? 0 : 1) }
        let currentWordLen = before.reversed().prefix { !$0.isWhitespace }.count
        let lastIsBoundary = before.last.map { $0.isWhitespace || $0.isPunctuation } ?? true
        switch policy.decideContext(.init(
            nonWhitespaceCount: nonWhitespace,
            currentWordLen: currentWordLen,
            rightContextIsClear: rightClear,
            lastCharIsBoundary: lastIsBoundary)
        ) {
        case .skip(let reason):
            Self.writeCapture("app=\(app ?? "?") source=\(source) result=\(reason)")
            dismissSuggestion()
            return
        case .request:
            break
        }
        lastRequestAt = Date()

        Self.writeCapture("app=\(app ?? "?") source=\(source) len=\(context.textBeforeCaret.count) result=REQUESTING")

        // Build the context envelope: where the user is, what they've recently
        // written, and what's on screen — so the model suggests an accurate next
        // step, not a generic continuation.
        history.update(app: app, textBeforeCaret: context.textBeforeCaret)
        context.appName = NSWorkspace.shared.frontmostApplication?.localizedName
        context.windowTitle = reader.focusedWindowTitle()
        context.recentHistory = history.recent()
        if settings.useScreenContext {
            context.screenContext = screenContext.recentText()
        }

        // Circuit breaker + rate limiter: don't fire when the key/model is known
        // bad or we're rate limited or over the per-minute cap.
        guard governor.allow() else {
            Self.writeCapture("app=\(app ?? "?") result=governor-\(governor.pausedReason ?? "rate-cap")")
            dismissSuggestion()
            return
        }

        // Models that don't return logprobs (gpt-5.x reasoning models, on-device)
        // can't be confidence-scored → the gate uses a stricter structural check.
        let strict = settings.engine == .local || settings.model.hasPrefix("gpt-5")
        let gate = CompletionEngine.GateContext(strict: strict, dismissed: lastDismissed)

        let anchor = overlayAnchor(state: state)
        engine.complete(
            context,
            gate: gate,
            onUpdate: { [weak self] partial in
                self?.present(partial, anchor: anchor, final: false)
            },
            onComplete: { [weak self] final in
                guard let self else { return }
                self.governor.clear()          // a successful response clears any breaker
                if let final, !final.isEmpty {
                    self.present(final, anchor: anchor, final: true)
                } else {
                    self.dismissSuggestion()
                }
            },
            onFailure: { [weak self] error in
                guard let self else { return }
                if let status = (error as? CueError)?.httpStatus {
                    self.governor.note(status: status, retryAfter: (error as? CueError)?.retryAfter)
                    self.menuBar.refresh()
                }
                self.dismissSuggestion()
            }
        )
    }

    /// Decide where to show the overlay: inline at the real caret for apps that
    /// expose it; otherwise at the user's last click in this app (their caret);
    /// otherwise near the focused window; otherwise the mouse.
    private func overlayAnchor(state: FocusedTextState?) -> OverlayController.Anchor {
        let axUsable = state.map { !CompletionContext(state: $0).isEmpty } ?? false
        if axUsable, let caret = state?.caretRect {
            return .caretRect(caret)
        }
        let currentApp = state?.bundleID ?? NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        if let click = lastClickAppKit, lastClickApp == currentApp {
            return .appKitPoint(click)
        }
        if let frame = state?.elementFrame ?? reader.focusedWindowFrame(),
           let rect = Self.anchor(fromElementFrame: frame) {
            return .caretRect(rect)
        }
        return .mouse
    }

    /// Turn a focused-element/window frame (AX top-left coords) into a thin anchor
    /// rect near its bottom-left — a reasonable spot for a terminal prompt when no
    /// caret or click is available.
    private static func anchor(fromElementFrame frame: CGRect?) -> CGRect? {
        guard let frame, frame.width > 0, frame.height > 0 else { return nil }
        let lineHeight: CGFloat = min(max(frame.height, 14), 22)
        return CGRect(x: frame.minX + 4, y: frame.maxY - lineHeight, width: 1, height: lineHeight)
    }

    private func present(_ suggestion: String, anchor: OverlayController.Anchor, final: Bool) {
        guard !suggestion.isEmpty else { return }
        currentSuggestion = suggestion
        suggestionVisible = true
        suggestionComplete = final
        overlay.show(suggestion, anchor: anchor)
    }

    /// After the user types a character into a suggestion, update the text now
    /// and re-anchor on the next runloop (once the app has inserted the
    /// character). No completion request is made.
    private func reanchor(_ text: String) {
        overlay.update(text)
        DispatchQueue.main.async { [weak self] in
            guard let self, self.suggestionVisible, self.currentSuggestion == text else { return }
            let anchor = self.overlayAnchor(state: self.reader.readFocusedText())
            self.overlay.show(text, anchor: anchor)
        }
    }
}
