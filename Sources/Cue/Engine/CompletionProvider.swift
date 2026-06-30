import Foundation

/// A source of text completions. Implementations stream the continuation so the
/// UI can paint the first words as soon as they arrive.
///
/// Each yielded value is the **cumulative** suggestion so far (not a delta), so
/// consumers can simply display the latest value.
protocol CompletionProvider: AnyObject {
    var displayName: String { get }

    /// Stream the continuation for `context`. The stream finishes when the model
    /// is done; it may finish with an error. Cancelling the consuming task (or
    /// terminating the stream) must cancel the underlying request.
    func stream(_ context: CompletionContext) -> AsyncThrowingStream<String, Error>
}

extension CompletionProvider {
    /// Convenience: collect the full (final) completion as a single value.
    func complete(_ context: CompletionContext) async throws -> String {
        var last = ""
        for try await partial in stream(context) {
            last = partial
        }
        return last
    }
}
