import Foundation

/// Cloud completion provider backed by the OpenAI Chat Completions API.
///
/// Uses streaming, stateless requests with a tight token budget for low latency.
/// The default model is `gpt-4.1-nano` (lowest TTFT, cheapest non-reasoning
/// model). The completion is prompt-engineered as a continuation (there is no
/// native fill-in-the-middle on chat models).
final class OpenAIProvider: CompletionProvider {

    let displayName = "OpenAI"

    /// Mutable so the model can be changed from settings without rebuilding.
    /// Set on the main thread and read on the request's background task, so the
    /// access is serialized with a lock to avoid a torn read of the String.
    var model: String {
        get { modelLock.lock(); defer { modelLock.unlock() }; return _model }
        set { modelLock.lock(); _model = newValue; modelLock.unlock() }
    }
    private var _model: String
    private let modelLock = NSLock()

    private let apiKey: () -> String?
    private let endpoint = URL(string: "https://api.openai.com/v1/chat/completions")!
    private let maxTokens: Int

    init(model: String = "gpt-4.1-nano", maxTokens: Int = 24, apiKey: @escaping () -> String?) {
        self._model = model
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
                        continuation.yield(Prompts.stripEcho(Prompts.sanitize(accumulated), given: context.textBeforeCaret))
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
        var body: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": Prompts.system(for: context)],
                ["role": "user", "content": Prompts.user(context)]
            ],
            "stream": true,
            "store": false
        ]
        if model.hasPrefix("gpt-5") {
            // GPT-5 family (reasoning models): use "none" reasoning for lowest
            // latency (rejects "minimal"); they require the default temperature
            // and do NOT support `stop` (we truncate at the first newline in
            // `sanitize` instead).
            body["max_completion_tokens"] = maxTokens
            body["reasoning_effort"] = "none"
        } else {
            body["max_tokens"] = maxTokens
            body["temperature"] = 0.3
            body["stop"] = ["\n"]
        }
        return body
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
