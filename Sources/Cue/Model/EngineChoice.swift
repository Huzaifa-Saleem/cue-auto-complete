import Foundation

/// Which completion backend Cue uses.
enum EngineChoice: String, CaseIterable, Identifiable {
    case openai
    case local

    var id: String { rawValue }

    var title: String {
        switch self {
        case .openai: return "OpenAI (cloud)"
        case .local:  return "On-device (Apple)"
        }
    }

    var subtitle: String {
        switch self {
        case .openai: return "Best quality. Sends the text near your cursor to OpenAI."
        case .local:  return "Private and offline. Runs Apple Intelligence on your Mac."
        }
    }
}
