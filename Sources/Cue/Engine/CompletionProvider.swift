import Foundation

/// A source of text completions. Implementations stream the suggestion so the UI
/// can paint the first words as soon as they arrive.
///
/// Each yielded `Suggestion.text` is the **cumulative** completion so far (not a
/// delta). The final yielded value carries a `confidence` when the model exposes
/// logprobs.
protocol CompletionProvider: AnyObject {
    var displayName: String { get }

    /// Whether partial (mid-stream) values should be shown. Providers that stream
    /// very fast (or want zero flicker) can set this false so only the gated final
    /// value is presented.
    var revealPartials: Bool { get }

    func stream(_ context: CompletionContext) -> AsyncThrowingStream<Suggestion, Error>
}

extension CompletionProvider {
    var revealPartials: Bool { true }

    /// Convenience: collect the full (final) completion text as a single value.
    func complete(_ context: CompletionContext) async throws -> String {
        var last = ""
        for try await partial in stream(context) {
            last = partial.text
        }
        return last
    }
}
