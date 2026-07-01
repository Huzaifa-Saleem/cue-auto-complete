import Foundation

/// A text transformation the user can apply to a selection.
enum RewriteAction: String, CaseIterable, Identifiable {
    case improve
    case professional
    case casual
    case fixGrammar
    case concise
    case expand
    case summarize
    case friendly
    case confident

    var id: String { rawValue }

    var title: String {
        switch self {
        case .improve:      return "Improve Writing"
        case .professional: return "Make Professional"
        case .casual:       return "Make Casual"
        case .fixGrammar:   return "Fix Spelling & Grammar"
        case .concise:      return "Make Concise"
        case .expand:       return "Expand"
        case .summarize:    return "Summarize"
        case .friendly:     return "Make Friendlier"
        case .confident:    return "Make Confident"
        }
    }

    /// SF Symbol name.
    var icon: String {
        switch self {
        case .improve:      return "wand.and.stars"
        case .professional: return "briefcase"
        case .casual:       return "face.smiling"
        case .fixGrammar:   return "checkmark.seal"
        case .concise:      return "scissors"
        case .expand:       return "arrow.up.left.and.arrow.down.right"
        case .summarize:    return "list.bullet.rectangle"
        case .friendly:     return "hand.wave"
        case .confident:    return "bolt"
        }
    }

    /// The instruction given to the model.
    var instruction: String {
        switch self {
        case .improve:
            return "Improve the writing so it is clearer, more natural, and well-structured, while preserving the original meaning and overall tone."
        case .professional:
            return "Rewrite the text in a polished, professional tone appropriate for the workplace, while keeping the same meaning."
        case .casual:
            return "Rewrite the text in a relaxed, casual, conversational tone, while keeping the same meaning."
        case .fixGrammar:
            return "Correct all spelling, grammar, and punctuation mistakes. Make only the necessary corrections and keep the wording, style, and tone as close to the original as possible."
        case .concise:
            return "Make the text more concise and to the point, removing redundancy without losing meaning."
        case .expand:
            return "Expand the text with more detail, examples, and clarity, while keeping the original tone."
        case .summarize:
            return "Summarize the text, capturing the key points concisely."
        case .friendly:
            return "Rewrite the text so it sounds warmer, kinder, and friendlier, while keeping the same meaning."
        case .confident:
            return "Rewrite the text so it sounds more confident and assertive, while keeping the same meaning."
        }
    }

    /// System prompt for this transformation.
    func systemPrompt() -> String {
        """
        You are an expert writing assistant. \(instruction)
        Preserve the original language and any formatting or markdown. Do not add \
        commentary, quotation marks, or explanations. Output ONLY the rewritten text.
        """
    }
}
