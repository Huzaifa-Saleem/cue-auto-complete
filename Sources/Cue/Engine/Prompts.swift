import Foundation

/// Shared prompt text and output cleanup used by every completion provider, so
/// cloud and on-device engines behave consistently.
enum Prompts {
    static let base = """
    You are an inline autocomplete engine. Continue the user's text from exactly \
    where it ends. Output ONLY the continuation — no quotes, no preamble, no \
    restating prior text. Continue at most one short phrase or sentence. If the \
    text already ends a complete thought, return an empty string.
    """

    /// App- and context-aware system prompt. Assembles a rich context envelope —
    /// where the user is, what they've recently written, and what's on screen —
    /// so the model suggests an accurate next step rather than a generic
    /// continuation.
    static func system(for context: CompletionContext) -> String {
        var prompt = base
        prompt += " The user is writing \(AppContextHint.describe(context.appBundleID, role: context.elementRole))."

        var where_ = ""
        if let app = context.appName, !app.isEmpty { where_ += " in \(app)" }
        if let title = context.windowTitle, !title.isEmpty { where_ += " — \(title)" }
        if !where_.isEmpty { prompt += "\n\nContext: the user is\(where_)." }

        if !context.recentHistory.isEmpty {
            let lines = context.recentHistory.map { "- \($0)" }.joined(separator: "\n")
            prompt += "\n\nRecently the user wrote (most recent last), for continuity of intent:\n\(lines)"
        }

        if let screen = context.screenContext, !screen.isEmpty {
            prompt += "\n\nText currently visible on screen (for reference only, do not quote it):\n\"\"\"\n\(screen)\n\"\"\""
        }

        if !context.textAfterCaret.isEmpty {
            prompt += "\n\nThe cursor position is marked <|cursor|>. Output ONLY the text that "
                + "fills in at the cursor and reads naturally into what follows; do NOT repeat "
                + "any text after <|cursor|>."
        }

        prompt += "\n\nUsing all of the above, continue what the user is currently typing."
        return prompt
    }

    /// The user/content portion. With no suffix it's just the text up to the
    /// caret; with a suffix, the cursor is marked so the model fills the gap.
    static func user(_ context: CompletionContext) -> String {
        guard !context.textAfterCaret.isEmpty else { return context.textBeforeCaret }
        return context.textBeforeCaret + "<|cursor|>" + context.textAfterCaret
    }

    /// Drop a leading newline and strip wrapping quotes the model may add despite
    /// instructions. Leading spaces are preserved (continuations often begin
    /// mid-word, after a space).
    static func sanitize(_ text: String, allowMultiline: Bool = false) -> String {
        var result = text
        if result.hasPrefix("\n") { result.removeFirst() }
        // Single-line modalities: keep only the first line (also covers models
        // without a `stop` parameter, e.g. GPT-5). Code/multiline keeps newlines.
        if !allowMultiline, let newline = result.firstIndex(of: "\n") {
            result = String(result[..<newline])
        }
        if result.count >= 2, result.hasPrefix("\""), result.hasSuffix("\"") {
            result = String(result.dropFirst().dropLast())
        }
        return result
    }

    /// Remove an echoed prefix: if the completion restates the tail of what the
    /// user already typed, strip that overlap so the ghost text is only the new
    /// part. Conservative — requires a 6+ character overlap.
    static func stripEcho(_ completion: String, given before: String) -> String {
        // Ignore trailing whitespace on the typed text so "live " still matches an
        // echoed "live,".
        var trimmed = before
        while let last = trimmed.last, last.isWhitespace { trimmed.removeLast() }
        guard !trimmed.isEmpty, !completion.isEmpty else { return completion }
        let b = Array(trimmed)
        let c = Array(completion)
        let maxK = min(b.count, c.count, 60)
        var k = maxK
        while k >= 3 {
            if Array(b.suffix(k)) == Array(c.prefix(k)) {
                // Only strip when the overlap ends on a word boundary, so we don't
                // cut a word in half ("de" + "december" must not become "cember").
                let after = c.dropFirst(k).first
                let boundaryOK = after == nil || after!.isWhitespace
                    || !(b.last!.isLetter && after!.isLetter)
                if boundaryOK { return String(c.dropFirst(k)) }
            }
            k -= 1
        }
        return completion
    }
}
