import Foundation

/// Maps the focused app (and element role) to a short description of what the
/// user is writing, so completions adopt the right tone and format.
enum AppContextHint {
    static func describe(_ bundleID: String?, role: String) -> String {
        let id = (bundleID ?? "").lowercased()

        if contains(id, "slack", "discord", "teams") {
            return "a casual team-chat message"
        }
        if contains(id, "mail", "outlook", "spark", "airmail", "sparkmail") {
            return "an email, in a professional but friendly tone"
        }
        if contains(id, "messages", "whatsapp", "telegram", "signal") {
            return "a casual text message"
        }
        if contains(id, "terminal", "iterm", "ghostty", "warp", "alacritty", "kitty") {
            return "a shell command"
        }
        if contains(id, "xcode", "vscode", "code", "sublime", "jetbrains", "intellij",
                    "pycharm", "zed", "cursor", "nova") {
            return "code or a code comment"
        }
        if contains(id, "notes", "obsidian", "notion", "bear", "craft", "logseq") {
            return "a note"
        }
        if contains(id, "safari", "chrome", "arc", "firefox", "edge", "brave") {
            return "text in a web page"
        }
        if contains(id, "word", "pages", "docs", "google") {
            return "a document"
        }
        return "text"
    }

    private static func contains(_ haystack: String, _ needles: String...) -> Bool {
        needles.contains { haystack.contains($0) }
    }
}
