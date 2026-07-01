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

    /// App- and context-aware system prompt: tells the model what kind of text
    /// the user is writing and whether text already follows the cursor.
    static func system(for context: CompletionContext) -> String {
        var prompt = base
        prompt += " The user is writing \(AppContextHint.describe(context.appBundleID, role: context.elementRole))."
        if !context.textAfterCaret.isEmpty {
            prompt += " Some text already follows the cursor; do not repeat it."
        }
        if let screen = context.screenContext, !screen.isEmpty {
            prompt += "\n\nFor reference, here is text currently visible on screen "
                + "(use it for context only, do not quote it):\n\"\"\"\n\(screen)\n\"\"\""
        }
        return prompt
    }

    /// The user/content portion: the text up to the caret. (Continuation beats
    /// fill-in-the-middle on chat models.)
    static func user(_ context: CompletionContext) -> String {
        context.textBeforeCaret
    }

    /// Drop a leading newline and strip wrapping quotes the model may add despite
    /// instructions. Leading spaces are preserved (continuations often begin
    /// mid-word, after a space).
    static func sanitize(_ text: String) -> String {
        var result = text
        if result.hasPrefix("\n") { result.removeFirst() }
        // Keep only the first line — inline suggestions are single-line, and
        // models without a `stop` parameter (GPT-5) may return more.
        if let newline = result.firstIndex(of: "\n") {
            result = String(result[..<newline])
        }
        if result.count >= 2, result.hasPrefix("\""), result.hasSuffix("\"") {
            result = String(result.dropFirst().dropLast())
        }
        return result
    }
}
