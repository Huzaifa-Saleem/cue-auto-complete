import Foundation

/// Transforms a block of text (rewrite / fix grammar / change tone) via the
/// OpenAI Chat Completions API. Unlike autocomplete this is a one-shot,
/// higher-quality request, so it defaults to a stronger model.
final class RewriteService {

    private let apiKey: () -> String?
    private let model: () -> String
    private let endpoint = URL(string: "https://api.openai.com/v1/chat/completions")!

    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 45
        return URLSession(configuration: config)
    }()

    init(apiKey: @escaping () -> String?, model: @escaping () -> String) {
        self.apiKey = apiKey
        self.model = model
    }

    func rewrite(_ text: String, action: RewriteAction, custom: String? = nil) async throws -> String {
        guard let key = apiKey(), !key.isEmpty else { throw CueError.missingAPIKey }

        let system: String
        if let custom, !custom.trimmingCharacters(in: .whitespaces).isEmpty {
            system = """
            You are an expert writing assistant. \(custom)
            Preserve the original language and formatting. Output ONLY the resulting text, \
            with no commentary, quotes, or explanation.
            """
        } else {
            system = action.systemPrompt()
        }

        // Budget generously: rewrites can be as long as the input plus some.
        let maxTokens = min(max(text.count / 2 + 256, 300), 1500)

        let body: [String: Any] = [
            "model": model(),
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": text]
            ],
            "temperature": 0.3,
            "max_tokens": maxTokens,
            "store": false
        ]

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw CueError.badResponse }
        guard http.statusCode == 200 else {
            let message = String(data: data, encoding: .utf8) ?? ""
            let retryAfter = http.value(forHTTPHeaderField: "retry-after").flatMap { TimeInterval($0) }
            throw CueError.api(status: http.statusCode, message: message, retryAfter: retryAfter)
        }

        let decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
        guard let content = decoded.choices.first?.message.content, !content.isEmpty else {
            throw CueError.badResponse
        }
        return content.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Free-form "Ask AI": follow an arbitrary instruction and return text to
    /// insert at the cursor (optionally acting on a selection).
    func ask(instruction: String, selection: String?) async throws -> String {
        guard let key = apiKey(), !key.isEmpty else { throw CueError.missingAPIKey }

        let system = """
        You are a helpful writing assistant embedded in the user's text field. \
        Follow the instruction and output ONLY the resulting text to insert — no \
        preamble, no quotes, no explanation.
        """
        var user = instruction
        if let selection, !selection.trimmingCharacters(in: .whitespaces).isEmpty {
            user += "\n\nThe user's selected text:\n\"\"\"\n\(selection)\n\"\"\""
        }

        let body: [String: Any] = [
            "model": model(),
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user]
            ],
            "temperature": 0.4,
            "max_tokens": 800,
            "store": false
        ]

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw CueError.badResponse }
        guard http.statusCode == 200 else {
            let message = String(data: data, encoding: .utf8) ?? ""
            let retryAfter = http.value(forHTTPHeaderField: "retry-after").flatMap { TimeInterval($0) }
            throw CueError.api(status: http.statusCode, message: message, retryAfter: retryAfter)
        }
        let decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
        guard let content = decoded.choices.first?.message.content, !content.isEmpty else {
            throw CueError.badResponse
        }
        return content.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private struct ChatResponse: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable { let content: String? }
            let message: Message
        }
        let choices: [Choice]
    }
}
