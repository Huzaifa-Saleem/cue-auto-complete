import Foundation

/// Coordinates completion requests on top of a provider, adding:
///  • an LRU cache keyed on the context, for instant repeats,
///  • cancellation of any in-flight request when a newer one arrives,
///  • main-thread delivery of streamed updates and the final result.
///
/// Callbacks are always invoked on the main thread. `onUpdate` may fire multiple
/// times (streaming, cumulative text); `onComplete` fires once with the final
/// suggestion or nil (empty/failed/cancelled).
final class CompletionEngine {

    var provider: CompletionProvider
    private let cache = LRUCache<String, String>(capacity: 256)
    private var currentTask: Task<Void, Never>?

    /// Monotonic request id. Every `complete`/`cancel` bumps it; callbacks that
    /// hop to the main actor verify they're still current before delivering, so a
    /// block already enqueued before cancellation can't re-show or clobber a
    /// suggestion. Accessed on the main thread only.
    private var generation = 0

    init(provider: CompletionProvider) {
        self.provider = provider
    }

    /// Request a completion for `context`. Cancels any previous request.
    func complete(
        _ context: CompletionContext,
        onUpdate: @escaping (String) -> Void,
        onComplete: @escaping (String?) -> Void
    ) {
        currentTask?.cancel()
        generation &+= 1
        let gen = generation

        if let cached = cache.value(forKey: context.cacheKey) {
            currentTask = nil
            if !cached.isEmpty { onUpdate(cached) }
            onComplete(cached.isEmpty ? nil : cached)
            return
        }

        let provider = self.provider
        currentTask = Task { [weak self] in
            var accumulated = ""
            do {
                for try await partial in provider.stream(context) {
                    if Task.isCancelled { return }
                    accumulated = partial
                    let value = partial
                    await MainActor.run { [weak self] in
                        guard let self, self.generation == gen else { return }
                        onUpdate(value)
                    }
                }
                if Task.isCancelled { return }
                let final = accumulated.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "" : accumulated
                await MainActor.run { [weak self] in
                    guard let self, self.generation == gen else { return }
                    self.cache.set(final, forKey: context.cacheKey)
                    Self.writeOutcome(final.isEmpty ? "EMPTY (model returned nothing)" : "OK: \(final)")
                    onComplete(final.isEmpty ? nil : final)
                }
            } catch is CancellationError {
                // Superseded by a newer request; ignore.
            } catch {
                Log.engine.error("completion failed: \(error.localizedDescription, privacy: .public)")
                Log.debug("engine", "completion failed: \(error.localizedDescription)")
                Self.writeOutcome("ERROR: \(error.localizedDescription)")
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
        // Invalidate any callbacks already enqueued by the cancelled task.
        generation &+= 1
    }

    /// Record the most recent completion outcome (for troubleshooting) to
    /// ~/Library/Application Support/Cue/completion.txt.
    private static func writeOutcome(_ line: String) {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Cue", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? (line + "\n").write(to: dir.appendingPathComponent("completion.txt"),
                                 atomically: true, encoding: .utf8)
    }
}
