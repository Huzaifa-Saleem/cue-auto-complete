import Foundation

/// Errors surfaced by completion providers and the engine.
enum CueError: LocalizedError {
    case missingAPIKey
    case badResponse
    case api(status: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "No OpenAI API key configured. Add one in Settings or set OPENAI_API_KEY."
        case .badResponse:
            return "The completion service returned an unexpected response."
        case .api(let status, let message):
            return "Completion API error (HTTP \(status)): \(message)"
        }
    }
}
