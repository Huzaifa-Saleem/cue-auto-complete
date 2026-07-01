import Foundation

/// Coordinates completion requests on top of a provider, adding:
///  • an LRU cache of the RAW model output (re-gated on every delivery, so a
///    threshold/app-mute change takes effect without eviction),
///  • cancellation of any in-flight request when a newer one arrives,
///  • a single `SuggestionGate` pass that decides whether to show anything,
///  • main-thread delivery.
///
/// Callbacks are always invoked on the main thread. `onUpdate` may fire multiple
/// times (streaming, cumulative text); `onComplete` fires once with the final
/// gated suggestion or nil (suppressed/empty/failed/cancelled).
final class CompletionEngine {

    /// Per-request inputs to the gate that the engine can't derive itself.
    struct GateContext {
        var strict = false           // model returns no logprobs (gpt-5.x / local)
        var dismissed: String? = nil // the suggestion the user just dismissed
        var deletions = ""           // recently-deleted text (avoid re-suggesting)
        var appFloor = 0.0           // per-app confidence floor (soft mute)
    }

    private struct CacheEntry {
        let raw: String
        let confidence: Confidence?
        let at: Date
    }

    var provider: CompletionProvider
    private let cache = LRUCache<String, CacheEntry>(capacity: 256)
    private var currentTask: Task<Void, Never>?
    private let negativeTTL: TimeInterval = 10

    /// Monotonic request id; every `complete`/`cancel` bumps it so a callback
    /// already enqueued on the main actor can't re-show a superseded suggestion.
    private var generation = 0

    init(provider: CompletionProvider) {
        self.provider = provider
    }

    /// Request a completion. Cancels any previous request.
    func complete(
        _ context: CompletionContext,
        gate: GateContext = GateContext(),
        onUpdate: @escaping (String) -> Void,
        onComplete: @escaping (String?) -> Void
    ) {
        currentTask?.cancel()
        generation &+= 1
        let gen = generation

        func evaluate(_ raw: String, _ confidence: Confidence?, isFinal: Bool) -> SuggestionGate.Verdict {
            SuggestionGate.evaluate(raw, context: context, confidence: confidence, isFinal: isFinal,
                                    strictNoConfidence: gate.strict, dismissedForKey: gate.dismissed,
                                    deletionBuffer: gate.deletions, appMeanProbFloor: gate.appFloor)
        }

        // Cache hit — re-gate the raw entry against the current context/thresholds.
        if let entry = cache.value(forKey: context.cacheKey),
           !(entry.raw.isEmpty && Date().timeIntervalSince(entry.at) > negativeTTL) {
            currentTask = nil
            let verdict = evaluate(entry.raw, entry.confidence, isFinal: true)
            onComplete(verdict.text)
            return
        }

        let provider = self.provider
        let reveal = provider.revealPartials
        currentTask = Task { [weak self] in
            var last = Suggestion(text: "", confidence: nil)
            do {
                for try await partial in provider.stream(context) {
                    if Task.isCancelled { return }
                    last = partial
                    if reveal {
                        let verdict = evaluate(partial.text, nil, isFinal: false)
                        if let text = verdict.text {
                            await MainActor.run { [weak self] in
                                guard let self, self.generation == gen else { return }
                                onUpdate(text)
                            }
                        }
                    }
                }
                if Task.isCancelled { return }
                let finalSuggestion = last
                let verdict = evaluate(finalSuggestion.text, finalSuggestion.confidence, isFinal: true)
                await MainActor.run { [weak self] in
                    guard let self, self.generation == gen else { return }
                    self.cache.set(CacheEntry(raw: finalSuggestion.text, confidence: finalSuggestion.confidence, at: Date()),
                                   forKey: context.cacheKey)
                    Self.writeOutcome(finalSuggestion, verdict: verdict)
                    onComplete(verdict.text)
                }
            } catch is CancellationError {
                // Superseded; ignore.
            } catch {
                Log.engine.error("completion failed: \(error.localizedDescription, privacy: .public)")
                Self.writeOutcome(nil, verdict: .init(text: nil, reason: "ERROR: \(error.localizedDescription)"))
                await MainActor.run { [weak self] in
                    guard let self, self.generation == gen else { return }
                    onComplete(nil)
                }
            }
        }
    }

    func cancel() {
        currentTask?.cancel()
        currentTask = nil
        generation &+= 1
    }

    // MARK: - Diagnostics

    private static func writeOutcome(_ suggestion: Suggestion?, verdict: SuggestionGate.Verdict) {
        let conf = suggestion?.confidence.map { String(format: "mean=%.2f min=%.1f n=%d", $0.meanProb, $0.minLogprob, $0.tokenCount) } ?? "conf=-"
        let status = verdict.text != nil ? "OK len=\(verdict.text?.count ?? 0) \(conf)" : "reject=\(verdict.reason) \(conf)"
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Cue", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? (status + "\n").write(to: dir.appendingPathComponent("completion.txt"), atomically: true, encoding: .utf8)
    }
}
