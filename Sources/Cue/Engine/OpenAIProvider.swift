import Foundation

/// Cloud completion provider backed by the OpenAI Chat Completions API.
///
/// Uses streaming, stateless requests with a tight token budget for low latency.
/// The default model is `gpt-4.1-nano` (lowest TTFT, cheapest non-reasoning
/// model). The completion is prompt-engineered as a continuation (there is no
/// native fill-in-the-middle on chat models).
final class OpenAIProvider: CompletionProvider {

    let displayName = "OpenAI"
    // Stream is short (<=~40 tokens) and confidence is only on the final value,
    // so present final-only: zero flicker, and the gate sees the whole thing.
    var revealPartials: Bool { false }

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

    /// Ephemeral (no shared cache/cookies) with bounded timeouts — never hang.
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 15
        return URLSession(configuration: config)
    }()

    init(model: String = "gpt-4.1-nano", apiKey: @escaping () -> String?) {
        self._model = model
        self.apiKey = apiKey
    }

    func stream(_ context: CompletionContext) -> AsyncThrowingStream<Suggestion, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    guard let key = apiKey(), !key.isEmpty else { throw CueError.missingAPIKey }

                    let profile = AppContextHint.profile(context.appBundleID, role: context.elementRole,
                                                         windowTitle: context.windowTitle)
                    var request = URLRequest(url: endpoint)
                    request.httpMethod = "POST"
                    request.timeoutInterval = 8
                    request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    request.httpBody = try JSONSerialization.data(withJSONObject: requestBody(context, profile: profile))

                    let (bytes, response) = try await session.bytes(for: request)
                    guard let http = response as? HTTPURLResponse else { throw CueError.badResponse }
                    guard http.statusCode == 200 else {
                        var message = ""
                        for try await line in bytes.lines { message += line }
                        let retryAfter = http.value(forHTTPHeaderField: "retry-after").flatMap { TimeInterval($0) }
                        throw CueError.api(status: http.statusCode, message: message, retryAfter: retryAfter)
                    }

                    func clean(_ acc: String) -> String {
                        Prompts.stripEcho(Prompts.sanitize(acc, allowMultiline: profile.allowMultiline),
                                          given: context.textBeforeCaret)
                    }

                    var accumulated = ""
                    var logprobs: [Double] = []
                    for try await line in bytes.lines {
                        if Task.isCancelled { break }
                        guard line.hasPrefix("data:") else { continue }
                        let payload = line.dropFirst("data:".count).trimmingCharacters(in: .whitespaces)
                        if payload == "[DONE]" { break }
                        guard let data = payload.data(using: .utf8),
                              let chunk = try? JSONDecoder().decode(StreamChunk.self, from: data),
                              let choice = chunk.choices.first
                        else { continue }
                        if let delta = choice.delta.content, !delta.isEmpty {
                            accumulated += delta
                            continuation.yield(Suggestion(text: clean(accumulated), confidence: nil))
                        }
                        if let lps = choice.logprobs?.content {
                            logprobs.append(contentsOf: lps.map { $0.logprob })
                        }
                    }
                    // Final value carries the confidence score.
                    continuation.yield(Suggestion(text: clean(accumulated), confidence: Self.score(logprobs)))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Confidence from token logprobs: drop a leading near-free token (usually the
    /// separating space), then geometric-mean + worst token.
    static func score(_ logprobs: [Double]) -> Confidence? {
        var v = logprobs
        if let first = v.first, first > -0.05, v.count > 1 { v.removeFirst() }
        guard !v.isEmpty else { return nil }
        let avg = v.reduce(0, +) / Double(v.count)
        return Confidence(avgLogprob: avg, minLogprob: v.min() ?? avg, tokenCount: v.count)
    }

    // MARK: - Request construction

    private func requestBody(_ context: CompletionContext, profile: ContextProfile) -> [String: Any] {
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
            // and do NOT support `stop`/`logprobs` (we truncate in `sanitize`).
            body["max_completion_tokens"] = profile.maxTokens
            body["reasoning_effort"] = "none"
        } else {
            body["max_tokens"] = profile.maxTokens
            body["temperature"] = profile.temperature
            if !profile.stop.isEmpty { body["stop"] = profile.stop }
            body["logprobs"] = true        // enables the confidence gate
        }
        return body
    }

    // MARK: - Stream decoding

    private struct StreamChunk: Decodable {
        struct Choice: Decodable {
            struct Delta: Decodable { let content: String? }
            struct LogProbs: Decodable {
                struct Token: Decodable { let logprob: Double }
                let content: [Token]?
            }
            let delta: Delta
            let logprobs: LogProbs?
        }
        let choices: [Choice]
    }
}
