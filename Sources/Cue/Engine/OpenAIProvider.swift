import Foundation

/// Cloud completion provider backed by the OpenAI Chat Completions API.
///
/// Uses streaming, stateless requests with a tight token budget for low latency.
/// The default model is `gpt-4.1-nano` (lowest TTFT, cheapest non-reasoning
/// model). The completion is prompt-engineered as a continuation (there is no
/// native fill-in-the-middle on chat models).
final class OpenAIProvider: CompletionProvider {

    let displayName = "OpenAI"

    private let model: String
    private let apiKey: () -> String?
    private let endpoint = URL(string: "https://api.openai.com/v1/chat/completions")!
    private let maxTokens: Int

    init(model: String = "gpt-4.1-nano", maxTokens: Int = 24, apiKey: @escaping () -> String?) {
        self.model = model
        self.maxTokens = maxTokens
        self.apiKey = apiKey
    }

    func stream(_ context: CompletionContext) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    guard let key = apiKey(), !key.isEmpty else { throw CueError.missingAPIKey }

                    var request = URLRequest(url: endpoint)
                    request.httpMethod = "POST"
                    request.timeoutInterval = 15
                    request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    request.httpBody = try JSONSerialization.data(withJSONObject: requestBody(context))

                    let (bytes, response) = try await URLSession.shared.bytes(for: request)
                    guard let http = response as? HTTPURLResponse else { throw CueError.badResponse }
                    guard http.statusCode == 200 else {
                        var message = ""
                        for try await line in bytes.lines { message += line }
                        throw CueError.api(status: http.statusCode, message: message)
                    }

                    var accumulated = ""
                    for try await line in bytes.lines {
                        if Task.isCancelled { break }
                        guard line.hasPrefix("data:") else { continue }
                        let payload = line.dropFirst("data:".count).trimmingCharacters(in: .whitespaces)
                        if payload == "[DONE]" { break }
                        guard let data = payload.data(using: .utf8),
                              let chunk = try? JSONDecoder().decode(StreamChunk.self, from: data),
                              let delta = chunk.choices.first?.delta.content, !delta.isEmpty
                        else { continue }
                        accumulated += delta
                        continuation.yield(Self.sanitize(accumulated))
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: - Request construction

    private func requestBody(_ context: CompletionContext) -> [String: Any] {
        [
            "model": model,
            "messages": [
                ["role": "system", "content": Self.systemPrompt],
                ["role": "user", "content": Self.userPrompt(context)]
            ],
            "max_tokens": maxTokens,
            "temperature": 0.3,
            "stream": true,
            "store": false,
            "stop": ["\n"]
        ]
    }

    static let systemPrompt = """
    You are an inline autocomplete engine. Continue the user's text from exactly \
    where it ends. Output ONLY the continuation — no quotes, no preamble, no \
    restating prior text. Continue at most one short phrase or sentence. If the \
    text already ends a complete thought, return an empty string.
    """

    static func userPrompt(_ context: CompletionContext) -> String {
        // Continuation prompt: provide the text up to the caret. Surrounding
        // suffix is omitted for now (continuation beats FIM on chat models).
        context.textBeforeCaret
    }

    /// Light cleanup: drop a leading newline and strip wrapping quotes if the
    /// model added them despite instructions. Leading spaces are preserved
    /// because the continuation often begins mid-word.
    static func sanitize(_ text: String) -> String {
        var result = text
        if result.hasPrefix("\n") { result.removeFirst() }
        if result.count >= 2, result.hasPrefix("\""), result.hasSuffix("\"") {
            result = String(result.dropFirst().dropLast())
        }
        return result
    }

    // MARK: - Stream decoding

    private struct StreamChunk: Decodable {
        struct Choice: Decodable {
            struct Delta: Decodable { let content: String? }
            let delta: Delta
        }
        let choices: [Choice]
    }
}
