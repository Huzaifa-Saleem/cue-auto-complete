import Foundation

/// Single source of truth for user-configurable settings. Persists to
/// `UserDefaults` (and the Keychain for the API key) and publishes changes so
/// the menu, the settings window, and the controller stay in sync.
///
/// `AppSettings` stores values and persists them; it does **not** apply side
/// effects (starting the tap, swapping providers). `CueController` observes it
/// and reacts.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    @Published var isEnabled: Bool { didSet { defaults.set(isEnabled, forKey: Keys.enabled) } }
    @Published var engine: EngineChoice { didSet { defaults.set(engine.rawValue, forKey: Keys.engine) } }
    @Published var model: String { didSet { defaults.set(model, forKey: Keys.model) } }
    @Published var debounceMs: Double { didSet { defaults.set(debounceMs, forKey: Keys.debounce) } }
    @Published var excludedBundleIDs: [String] { didSet { defaults.set(excludedBundleIDs, forKey: Keys.excluded) } }
    @Published var toggleHotkeyEnabled: Bool { didSet { defaults.set(toggleHotkeyEnabled, forKey: Keys.toggleHotkey) } }
    @Published var useScreenContext: Bool { didSet { defaults.set(useScreenContext, forKey: Keys.screenContext) } }
    @Published var rewriteHotkeyEnabled: Bool { didSet { defaults.set(rewriteHotkeyEnabled, forKey: Keys.rewriteHotkey) } }
    @Published var rewriteModel: String { didSet { defaults.set(rewriteModel, forKey: Keys.rewriteModel) } }
    @Published var voiceEnabled: Bool { didSet { defaults.set(voiceEnabled, forKey: Keys.voiceEnabled) } }
    @Published var whisperModel: String { didSet { defaults.set(whisperModel, forKey: Keys.whisperModel) } }
    @Published var accentPreset: AccentPreset { didSet { defaults.set(accentPreset.rawValue, forKey: Keys.accent) } }
    @Published var hasCompletedOnboarding: Bool { didSet { defaults.set(hasCompletedOnboarding, forKey: Keys.onboarded) } }

    static let whisperModels = ["tiny.en", "base.en", "small.en"]

    /// Reflects whether a usable API key exists (env or Keychain). Published so
    /// the UI can show key status without reading the secret.
    @Published private(set) var hasAPIKey: Bool = false

    // gpt-4.1-nano is the inline default: it supports logprobs (confidence
    // gating), a `stop` sequence, and a low temperature for stable, deterministic
    // ghost text. gpt-5.x are reasoning models (no logprobs/stop, forced
    // temperature) — available, but not ideal for inline suggestions.
    static let availableModels = ["gpt-4.1-nano", "gpt-4.1-mini", "gpt-5.4-nano", "gpt-5.4-mini", "gpt-4o-mini"]

    static let defaultExclusions = [
        "com.1password.1password",
        "com.agilebits.onepassword7",
        "com.apple.keychainaccess"
    ]

    private init() {
        if defaults.object(forKey: Keys.enabled) == nil { defaults.set(true, forKey: Keys.enabled) }
        isEnabled = defaults.bool(forKey: Keys.enabled)
        engine = defaults.string(forKey: Keys.engine).flatMap(EngineChoice.init) ?? .openai
        var loadedModel = defaults.string(forKey: Keys.model) ?? Self.availableModels[0]
        // V3: reverse the earlier V2 force-move to the reasoning model; the
        // confidence-capable gpt-4.1-nano is the better inline default.
        if !defaults.bool(forKey: Keys.modelMigratedV3) {
            defaults.set(true, forKey: Keys.modelMigratedV3)
            if loadedModel == "gpt-5.4-nano" {
                loadedModel = "gpt-4.1-nano"
                defaults.set(loadedModel, forKey: Keys.model)
            }
        }
        model = loadedModel
        debounceMs = defaults.object(forKey: Keys.debounce) != nil
            ? defaults.double(forKey: Keys.debounce) : 180
        excludedBundleIDs = defaults.stringArray(forKey: Keys.excluded) ?? Self.defaultExclusions
        if defaults.object(forKey: Keys.toggleHotkey) == nil { defaults.set(true, forKey: Keys.toggleHotkey) }
        toggleHotkeyEnabled = defaults.bool(forKey: Keys.toggleHotkey)
        useScreenContext = defaults.bool(forKey: Keys.screenContext) // default false
        if defaults.object(forKey: Keys.rewriteHotkey) == nil { defaults.set(true, forKey: Keys.rewriteHotkey) }
        rewriteHotkeyEnabled = defaults.bool(forKey: Keys.rewriteHotkey)
        rewriteModel = defaults.string(forKey: Keys.rewriteModel) ?? "gpt-4.1-mini"
        voiceEnabled = defaults.bool(forKey: Keys.voiceEnabled) // default false (downloads a model)
        whisperModel = defaults.string(forKey: Keys.whisperModel) ?? "base.en"
        accentPreset = defaults.string(forKey: Keys.accent).flatMap(AccentPreset.init) ?? .blue
        hasCompletedOnboarding = defaults.bool(forKey: Keys.onboarded)
        hasAPIKey = (effectiveAPIKey?.isEmpty == false)
    }

    // MARK: - API key (Keychain + env override)

    /// The key actually used for requests: environment first (handy for dev),
    /// then the Keychain.
    var effectiveAPIKey: String? {
        if let env = ProcessInfo.processInfo.environment["OPENAI_API_KEY"], !env.isEmpty {
            return env
        }
        let stored = KeychainStore.get(account: KeychainStore.openAIKeyAccount)
        return (stored?.isEmpty == false) ? stored : nil
    }

    /// Whether the key is supplied via the environment (and thus not editable in
    /// the UI).
    var apiKeyFromEnvironment: Bool {
        !(ProcessInfo.processInfo.environment["OPENAI_API_KEY"]?.isEmpty ?? true)
    }

    /// The Keychain-stored key (empty if none). Setting persists to the Keychain.
    var storedAPIKey: String {
        get { KeychainStore.get(account: KeychainStore.openAIKeyAccount) ?? "" }
        set {
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                KeychainStore.delete(account: KeychainStore.openAIKeyAccount)
            } else {
                KeychainStore.set(trimmed, account: KeychainStore.openAIKeyAccount)
            }
            hasAPIKey = (effectiveAPIKey?.isEmpty == false)
        }
    }

    func isExcluded(_ bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        return excludedBundleIDs.contains(bundleID)
    }

    private enum Keys {
        static let enabled = "CueSuggestionsEnabled"
        static let engine = "CueEngineChoice"
        static let model = "CueModel"
        static let debounce = "CueDebounceMs"
        static let excluded = "CueExcludedBundleIDs"
        static let toggleHotkey = "CueToggleHotkeyEnabled"
        static let screenContext = "CueUseScreenContext"
        static let modelMigratedV2 = "CueModelMigratedV2"
        static let modelMigratedV3 = "CueModelMigratedV3"
        static let rewriteHotkey = "CueRewriteHotkeyEnabled"
        static let rewriteModel = "CueRewriteModel"
        static let voiceEnabled = "CueVoiceEnabled"
        static let whisperModel = "CueWhisperModel"
        static let accent = "CueAccentPreset"
        static let onboarded = "CueHasCompletedOnboarding"
    }
}
