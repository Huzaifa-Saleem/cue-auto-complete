import Foundation

/// Errors surfaced by completion providers and the engine.
enum CueError: LocalizedError {
    case missingAPIKey
    case badResponse
    case api(status: Int, message: String, retryAfter: TimeInterval?)

    /// HTTP status if this is an API error, for the request governor.
    var httpStatus: Int? {
        if case .api(let status, _, _) = self { return status }
        return nil
    }

    var retryAfter: TimeInterval? {
        if case .api(_, _, let retryAfter) = self { return retryAfter }
        return nil
    }

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "No OpenAI API key configured. Add one in Settings or set OPENAI_API_KEY."
        case .badResponse:
            return "The completion service returned an unexpected response."
        case .api(let status, let message, _):
            return "Completion API error (HTTP \(status)): \(message)"
        }
    }
}
