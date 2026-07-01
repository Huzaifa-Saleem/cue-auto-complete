import Foundation

/// Per-modality generation parameters, so completions fit what's being written:
/// short and single-line for chat, longer and multi-line for code, deterministic
/// for shell, etc.
struct ContextProfile {
    let toneClause: String
    let maxTokens: Int
    let temperature: Double
    let stop: [String]
    let allowMultiline: Bool
}

/// Maps the focused app to a modality → a tone description and a `ContextProfile`.
enum AppContextHint {
    enum Modality {
        case chat, message, email, terminal, code, note, web, document, generic
    }

    static func modality(_ bundleID: String?) -> Modality {
        let id = (bundleID ?? "").lowercased()
        if contains(id, "slack", "discord", "teams") { return .chat }
        if contains(id, "mail", "outlook", "spark", "airmail", "sparkmail") { return .email }
        if contains(id, "messages", "whatsapp", "telegram", "signal") { return .message }
        if contains(id, "terminal", "iterm", "ghostty", "warp", "alacritty", "kitty") { return .terminal }
        if contains(id, "xcode", "vscode", "code", "sublime", "jetbrains", "intellij",
                    "pycharm", "zed", "cursor", "nova") { return .code }
        if contains(id, "notes", "obsidian", "notion", "bear", "craft", "logseq") { return .note }
        if contains(id, "safari", "chrome", "arc", "firefox", "edge", "brave") { return .web }
        if contains(id, "word", "pages", "docs", "google") { return .document }
        return .generic
    }

    static func describe(_ bundleID: String?, role: String) -> String {
        switch modality(bundleID) {
        case .chat:      return "a casual team-chat message"
        case .message:   return "a casual text message"
        case .email:     return "an email, in a professional but friendly tone"
        case .terminal:  return "a shell command"
        case .code:      return "code or a code comment"
        case .note:      return "a note"
        case .web:       return "text in a web page"
        case .document:  return "a document"
        case .generic:   return "text"
        }
    }

    static func profile(_ bundleID: String?, role: String, windowTitle: String?) -> ContextProfile {
        let tone = describe(bundleID, role: role)
        switch modality(bundleID) {
        case .chat, .message:
            return ContextProfile(toneClause: tone, maxTokens: 18, temperature: 0.2, stop: ["\n"], allowMultiline: false)
        case .email, .document, .note:
            // stop at the first newline so the model never emits a second line
            // that `sanitize` truncates — that would leave the truncated tokens
            // wrongly counted in the confidence score.
            return ContextProfile(toneClause: tone, maxTokens: 40, temperature: 0.3, stop: ["\n"], allowMultiline: false)
        case .terminal:
            return ContextProfile(toneClause: tone, maxTokens: 32, temperature: 0.0, stop: ["\n"], allowMultiline: false)
        case .code:
            return ContextProfile(toneClause: tone, maxTokens: 80, temperature: 0.1, stop: [], allowMultiline: true)
        case .web, .generic:
            return ContextProfile(toneClause: tone, maxTokens: 24, temperature: 0.2, stop: ["\n"], allowMultiline: false)
        }
    }

    private static func contains(_ haystack: String, _ needles: String...) -> Bool {
        needles.contains { haystack.contains($0) }
    }
}
