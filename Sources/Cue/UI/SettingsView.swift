import SwiftUI
import AppKit

/// The Settings window content: a classic macOS tabbed preferences layout.
struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    let permissions: PermissionsManager
    let localAvailability: () -> LocalProvider.Availability

    /// Called to re-run the onboarding flow (injected by the window controller).
    var onReplayOnboarding: () -> Void = {}

    var body: some View {
        TabView {
            GeneralTab(settings: settings, permissions: permissions, localAvailability: localAvailability)
                .tabItem { Label("General", systemImage: "gearshape") }
            AppearanceTab(settings: settings)
                .tabItem { Label("Appearance", systemImage: "paintpalette") }
            OpenAITab(settings: settings)
                .tabItem { Label("OpenAI", systemImage: "cloud") }
            PrivacyTab(settings: settings)
                .tabItem { Label("Privacy", systemImage: "hand.raised") }
            GuideTab()
                .tabItem { Label("Guide", systemImage: "book") }
            AccountTab(onReplayOnboarding: onReplayOnboarding)
                .tabItem { Label("Account", systemImage: "person.crop.circle") }
            AboutTab()
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 560, height: 480)
        .tint(settings.accentPreset.solid)
    }
}

// MARK: - Appearance

private struct AppearanceTab: View {
    @ObservedObject var settings: AppSettings
    var body: some View {
        Form {
            Section("Accent") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                    ForEach(AccentPreset.allCases) { preset in
                        Button {
                            withAnimation(Theme.snappy) { settings.accentPreset = preset }
                        } label: {
                            VStack(spacing: 5) {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(preset.gradient)
                                    .frame(height: 40)
                                    .overlay(RoundedRectangle(cornerRadius: 9)
                                        .strokeBorder(.primary.opacity(settings.accentPreset == preset ? 0.9 : 0), lineWidth: 2))
                                Text(preset.name).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .scaleEffect(settings.accentPreset == preset ? 1.04 : 1)
                    }
                }
                .padding(.vertical, 4)
                Text("Used for highlights and primary actions. The rest of Cue stays clean and neutral.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

/// Shows Whisper model download progress / ready state.
private struct VoiceDownloadRow: View {
    @ObservedObject private var voice = VoiceService.shared
    var body: some View {
        if let progress = voice.downloadProgress {
            HStack(spacing: 10) {
                ProgressView(value: progress).frame(width: 140)
                Text("Downloading model… \(Int(progress * 100))%")
                    .font(.caption).foregroundStyle(.secondary)
            }
        } else if voice.isModelReady {
            Label("Model ready", systemImage: "checkmark.circle.fill")
                .font(.caption).foregroundStyle(.green)
        }
    }
}

// MARK: - Guide

private struct GuideTab: View {
    @ObservedObject private var settings = AppSettings.shared

    private struct Entry { let icon: String; let title: String; let keys: [String]; let body: String }
    private let entries: [Entry] = [
        Entry(icon: "text.cursor", title: "Autocomplete", keys: ["Tab"],
              body: "As you type, Cue suggests a completion in dimmed ghost text at your cursor. Press Tab to accept, keep typing to accept word-by-word, or Esc to dismiss. Works inline in native apps; elsewhere the suggestion shows in the command palette."),
        Entry(icon: "command", title: "Command palette", keys: ["⌃", "⌥", "Space"],
              body: "Your launcher for everything: insert the current suggestion, rewrite the selection, dictate, pause/resume, or type a free “Ask AI” request (e.g. “reply saying I’ll be late”, “translate to Spanish”) and insert the result at your cursor. Always centered on screen."),
        Entry(icon: "text.badge.checkmark", title: "Rewrite selection", keys: ["⌃", "⌥", "K"],
              body: "Select any text, press the shortcut, and pick a transformation — Improve, Professional, Casual, Fix Grammar, Concise, Expand, Summarize, Friendlier, Confident. The result replaces your selection in place, in any app."),
        Entry(icon: "mic", title: "Dictation", keys: ["⌃", "⌥", "D"],
              body: "Press to start, speak, press again to stop. Your speech is transcribed by an on-device Whisper model and typed into the focused field — private, offline, and free. Enable it in General (downloads a small model once)."),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(entries.indices, id: \.self) { i in
                    let e = entries[i]
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: e.icon)
                            .font(.title3).foregroundStyle(settings.accentPreset.solid)
                            .frame(width: 26)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(e.title).fontWeight(.semibold)
                                Spacer()
                                ForEach(e.keys, id: \.self) { k in
                                    Text(k).font(.caption.monospaced())
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(Theme.selection, in: RoundedRectangle(cornerRadius: 5))
                                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.hairline))
                                }
                            }
                            Text(e.body).font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    .padding(14)
                    .background(Theme.selection.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
                }
                Text("Change any shortcut on/off in General. Cue never logs your keystrokes; only the text needed for a single suggestion is sent when you use the cloud engine.")
                    .font(.caption).foregroundStyle(.secondary).padding(.top, 4)
            }
            .padding(18)
        }
        .tint(settings.accentPreset.solid)
    }
}

// MARK: - Account

private struct AccountTab: View {
    @ObservedObject private var auth = AuthService.shared
    var onReplayOnboarding: () -> Void

    var body: some View {
        Form {
            if let account = auth.account {
                Section {
                    HStack(spacing: 14) {
                        ZStack {
                            Circle().fill(AppSettings.shared.accentPreset.gradient).frame(width: 52, height: 52)
                            Text(account.initials).font(.headline).foregroundStyle(.white)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(account.displayName).font(.headline)
                            Text(account.email).font(.subheadline).foregroundStyle(.secondary)
                            Text("Signed in with \(account.provider == "apple" ? "Apple" : "email")")
                                .font(.caption).foregroundStyle(.tertiary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 4)
                }
                Section {
                    Button("Replay onboarding", action: onReplayOnboarding)
                    Button("Sign out", role: .destructive) { auth.signOut() }
                }
            } else {
                Section {
                    Text("You're not signed in.").foregroundStyle(.secondary)
                    Button("Sign in", action: onReplayOnboarding)
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - General

private struct GeneralTab: View {
    @ObservedObject var settings: AppSettings
    let permissions: PermissionsManager
    let localAvailability: () -> LocalProvider.Availability
    @State private var tick = 0

    private let recheck = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section {
                Toggle("Enable suggestions", isOn: $settings.isEnabled)
                Text("When on, Cue suggests completions as you type. Press Tab to accept.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Command palette (⌃⌥Space)", isOn: $settings.toggleHotkeyEnabled)
                Text("Press Control-Option-Space anywhere to open the Cue palette: insert the current suggestion, rewrite the selection, dictate, pause/resume, or Ask AI for anything.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Rewrite") {
                Toggle("Rewrite hotkey (⌃⌥K)", isOn: $settings.rewriteHotkeyEnabled)
                Text("Select text in any app, press Control-Option-K, and pick a transformation — make it professional or casual, fix grammar, shorten, expand, and more.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Voice-to-text") {
                Toggle("Dictation hotkey (⌃⌥D)", isOn: $settings.voiceEnabled)
                Picker("Model", selection: $settings.whisperModel) {
                    ForEach(AppSettings.whisperModels, id: \.self) { Text($0).tag($0) }
                }
                .disabled(!settings.voiceEnabled)
                VoiceDownloadRow()
                Text("Press Control-Option-D to start/stop dictation; the transcription is typed into the focused field. Runs a local Whisper model on-device (downloaded once on first use, ~40–150MB) — free, private, offline.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Suggestion engine") {
                Picker("Engine", selection: $settings.engine) {
                    ForEach(EngineChoice.allCases) { choice in
                        Text(choice.title).tag(choice)
                    }
                }
                Text(settings.engine.subtitle)
                    .font(.caption).foregroundStyle(.secondary)
                if case .unavailable(let reason) = localAvailability() {
                    Label(reason, systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            Section("Speed") {
                HStack {
                    Text("Suggestion delay")
                    Slider(value: $settings.debounceMs, in: 50...600, step: 10)
                    Text("\(Int(settings.debounceMs)) ms").monospacedDigit().frame(width: 56, alignment: .trailing)
                }
                Text("How long to wait after you stop typing before suggesting. Lower is snappier; higher saves requests.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Permissions") {
                permissionRow(
                    name: "Accessibility",
                    granted: permissions.hasAccessibility,
                    detail: "Read the text field and caret you're typing in."
                ) { permissions.requestAccessibility(); permissions.openAccessibilitySettings() }

                permissionRow(
                    name: "Input Monitoring",
                    granted: permissions.hasInputMonitoring,
                    detail: "Detect keystrokes that trigger suggestions."
                ) { permissions.requestInputMonitoring(); permissions.openInputMonitoringSettings() }
            }
            .id(tick) // re-evaluate permission state on the timer
        }
        .formStyle(.grouped)
        .onReceive(recheck) { _ in tick &+= 1 }
    }

    private func permissionRow(name: String, granted: Bool, detail: String, action: @escaping () -> Void) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Image(systemName: granted ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(granted ? .green : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if !granted {
                Button("Grant…", action: action)
            }
        }
    }
}

// MARK: - OpenAI

private struct OpenAITab: View {
    @ObservedObject var settings: AppSettings
    @State private var keyDraft = ""
    @State private var savedFlash = false

    enum TestStatus: Equatable {
        case idle, running
        case success(String), failure(String)
    }
    @State private var testStatus: TestStatus = .idle

    var body: some View {
        Form {
            Section("API key") {
                if settings.apiKeyFromEnvironment {
                    Label("Using OPENAI_API_KEY from your environment.", systemImage: "terminal")
                        .font(.callout)
                } else {
                    TextField("sk-...", text: $keyDraft)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                        .autocorrectionDisabled(true)
                    HStack {
                        Button("Save") {
                            settings.storedAPIKey = keyDraft
                            savedFlash = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { savedFlash = false }
                        }
                        .disabled(keyDraft.trimmingCharacters(in: .whitespaces).isEmpty)
                        Button("Clear") {
                            settings.storedAPIKey = ""
                            keyDraft = ""
                        }
                        Spacer()
                        if savedFlash {
                            Label("Saved", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green).font(.caption)
                        } else if settings.hasAPIKey {
                            Label("Key stored", systemImage: "lock.fill")
                                .foregroundStyle(.secondary).font(.caption)
                        }
                    }
                    Text("Stored securely in your Keychain. Get a key at platform.openai.com.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            Section("Model") {
                Picker("Model", selection: $settings.model) {
                    ForEach(AppSettings.availableModels, id: \.self) { Text($0).tag($0) }
                }
                Text("gpt-4.1-nano is fastest and cheapest. Larger models improve quality at higher latency.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Rewrite model") {
                Picker("Rewrite", selection: $settings.rewriteModel) {
                    ForEach(AppSettings.availableModels, id: \.self) { Text($0).tag($0) }
                }
                Text("Used for the ⌃⌥K rewrite feature. A stronger model (e.g. gpt-4.1-mini) gives better rewrites; latency matters less here.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Connection") {
                HStack {
                    Button("Test connection") { Task { await runTest() } }
                        .disabled(testStatus == .running)
                    if testStatus == .running { ProgressView().controlSize(.small) }
                    Spacer()
                }
                switch testStatus {
                case .idle, .running:
                    EmptyView()
                case .success(let text):
                    Label("Working — \"\(text)\"", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green).font(.caption)
                case .failure(let message):
                    Label(message, systemImage: "xmark.circle.fill")
                        .foregroundStyle(.red).font(.caption)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { keyDraft = settings.storedAPIKey }
    }

    private func runTest() async {
        testStatus = .running
        let provider = OpenAIProvider(model: settings.model,
                                      apiKey: { AppSettings.shared.effectiveAPIKey })
        let context = CompletionContext(state: FocusedTextState(
            value: "The sky is ", selectedRange: CFRange(location: 11, length: 0),
            caretRect: nil, role: "AXTextField", bundleID: nil))
        do {
            let result = try await provider.complete(context)
            let trimmed = result.trimmingCharacters(in: .whitespacesAndNewlines)
            testStatus = .success(trimmed.isEmpty ? "connected" : trimmed)
        } catch {
            testStatus = .failure(error.localizedDescription)
        }
    }
}

// MARK: - Privacy

private struct PrivacyTab: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        Form {
            Section {
                Label("Secure fields (passwords) are never read.", systemImage: "lock.shield")
                Label("With the cloud engine, only the text near your cursor is sent, after you pause.",
                      systemImage: "cloud")
                Label("With the on-device engine, nothing leaves your Mac.", systemImage: "desktopcomputer")
            }

            Section("Screen context (experimental)") {
                Toggle("Use what's on screen for better suggestions", isOn: $settings.useScreenContext)
                    .onChange(of: settings.useScreenContext) { _, on in
                        if on { _ = ScreenContextManager.requestPermission() }
                    }
                Text("Periodically reads visible on-screen text (via OCR) so suggestions can use surrounding context, e.g. the messages above a chat box. Requires Screen Recording permission. Off by default.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Excluded apps") {
                if settings.excludedBundleIDs.isEmpty {
                    Text("No apps excluded.").foregroundStyle(.secondary)
                } else {
                    ForEach(settings.excludedBundleIDs, id: \.self) { id in
                        HStack {
                            Text(id).font(.callout)
                            Spacer()
                            Button {
                                settings.excludedBundleIDs.removeAll { $0 == id }
                            } label: {
                                Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
                Button("Add Application…", action: addApplication)
                Text("Cue won't suggest anything while these apps are focused.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func addApplication() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url,
           let bundle = Bundle(url: url), let id = bundle.bundleIdentifier {
            if !settings.excludedBundleIDs.contains(id) {
                settings.excludedBundleIDs.append(id)
            }
        }
    }
}

// MARK: - About

private struct AboutTab: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "text.cursor")
                .font(.system(size: 52, weight: .regular))
                .foregroundStyle(Theme.ink)
                .padding(.top, 24)
            Text(AppInfo.name).font(.title.bold())
            Text(AppInfo.tagline).foregroundStyle(.secondary)
            Text("Version \(AppInfo.displayVersion)").font(.caption).foregroundStyle(.secondary)
            Spacer()
            Text("© 2026 Huzaifa Saleem · MIT licensed")
                .font(.caption2).foregroundStyle(.secondary)
                .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
