import XCTest
@testable import Cue

/// A controllable provider that yields a fixed sequence of cumulative partials.
private final class MockProvider: CompletionProvider {
    let displayName = "Mock"
    var revealPartials: Bool { true }
    let partials: [String]
    let delayNs: UInt64

    init(partials: [String], delayNs: UInt64 = 0) {
        self.partials = partials
        self.delayNs = delayNs
    }

    func stream(_ context: CompletionContext) -> AsyncThrowingStream<Suggestion, Error> {
        let partials = self.partials
        let delayNs = self.delayNs
        return AsyncThrowingStream { continuation in
            let task = Task {
                for p in partials {
                    if Task.isCancelled { break }
                    if delayNs > 0 { try? await Task.sleep(nanoseconds: delayNs) }
                    // High confidence so the gate passes these test values.
                    continuation.yield(Suggestion(text: p, confidence: Confidence(avgLogprob: -0.01, minLogprob: -0.02, tokenCount: 3)))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

@MainActor
final class CompletionEngineTests: XCTestCase {

    private func context(_ text: String) -> CompletionContext {
        CompletionContext(state: FocusedTextState(
            value: text, selectedRange: CFRange(location: text.utf16.count, length: 0),
            caretRect: nil, role: "AXTextArea", bundleID: "com.test"))
    }

    func testDeliversCumulativeUpdatesAndFinal() async {
        let engine = CompletionEngine(provider: MockProvider(partials: ["he", "hello"]))
        var updates: [String] = []
        var finalValue: String?
        let done = expectation(description: "complete")
        engine.complete(context("say "),
                        onUpdate: { updates.append($0) },
                        onComplete: { finalValue = $0; done.fulfill() })
        await fulfillment(of: [done], timeout: 2)
        XCTAssertEqual(updates.last, "hello")
        XCTAssertEqual(finalValue, "hello")
    }

    func testEmptyCompletionYieldsNil() async {
        let engine = CompletionEngine(provider: MockProvider(partials: ["   "]))
        var finalValue: String? = "sentinel"
        let done = expectation(description: "complete")
        engine.complete(context("x "),
                        onUpdate: { _ in },
                        onComplete: { finalValue = $0; done.fulfill() })
        await fulfillment(of: [done], timeout: 2)
        XCTAssertNil(finalValue)
    }

    func testSecondIdenticalRequestHitsCache() async {
        let engine = CompletionEngine(provider: MockProvider(partials: ["world"]))
        let ctx = context("hello ")

        let first = expectation(description: "first")
        engine.complete(ctx, onUpdate: { _ in }, onComplete: { _ in first.fulfill() })
        await fulfillment(of: [first], timeout: 2)

        // Swap in a provider that yields nothing; an identical request must still
        // return the cached "world".
        engine.provider = MockProvider(partials: [])
        var finalValue: String?
        let second = expectation(description: "second")
        engine.complete(ctx, onUpdate: { _ in }, onComplete: { finalValue = $0; second.fulfill() })
        await fulfillment(of: [second], timeout: 2)
        XCTAssertEqual(finalValue, "world")
    }

    func testCancelSuppressesLateCallbacks() async {
        // Slow stream; cancel before it finishes and confirm no completion fires.
        let engine = CompletionEngine(provider: MockProvider(partials: ["a", "b", "c"], delayNs: 80_000_000))
        var completed = false
        engine.complete(context("z "), onUpdate: { _ in }, onComplete: { _ in completed = true })
        engine.cancel()
        // Wait past when the stream would have finished.
        try? await Task.sleep(nanoseconds: 400_000_000)
        XCTAssertFalse(completed, "cancelled request must not deliver a completion")
    }
}
