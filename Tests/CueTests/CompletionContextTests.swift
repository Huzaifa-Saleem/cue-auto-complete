import XCTest
@testable import Cue

final class CompletionContextTests: XCTestCase {

    private func state(_ value: String, caret: Int, after: Bool = false) -> FocusedTextState {
        FocusedTextState(
            value: value,
            selectedRange: CFRange(location: caret, length: 0),
            caretRect: nil,
            role: "AXTextArea",
            bundleID: "com.example.app"
        )
    }

    func testSplitAtCaret() {
        let ctx = CompletionContext(state: state("Hello world", caret: 5))
        XCTAssertEqual(ctx.textBeforeCaret, "Hello")
        XCTAssertEqual(ctx.textAfterCaret, " world")
    }

    func testSplitAtEnd() {
        let ctx = CompletionContext(state: state("Hello", caret: 5))
        XCTAssertEqual(ctx.textBeforeCaret, "Hello")
        XCTAssertEqual(ctx.textAfterCaret, "")
    }

    func testSplitWithEmojiUTF16Offset() {
        // "👍" is two UTF-16 units; caret after it (offset 2) then "ok".
        let ctx = CompletionContext(state: state("👍ok", caret: 2))
        XCTAssertEqual(ctx.textBeforeCaret, "👍")
        XCTAssertEqual(ctx.textAfterCaret, "ok")
    }

    func testBeforeCaretIsCappedToSuffix() {
        let long = String(repeating: "a", count: 3000)
        let ctx = CompletionContext(state: state(long, caret: 3000))
        XCTAssertEqual(ctx.textBeforeCaret.count, 2000)
    }

    func testIsEmptyWhenOnlyWhitespace() {
        XCTAssertTrue(CompletionContext(state: state("   \n ", caret: 5)).isEmpty)
        XCTAssertFalse(CompletionContext(state: state("hi", caret: 2)).isEmpty)
    }

    func testCaretSplitsWord() {
        // caret in the middle of "world"
        XCTAssertTrue(CompletionContext(state: state("a world", caret: 3)).caretSplitsWord)
        // caret at a space boundary
        XCTAssertFalse(CompletionContext(state: state("a world", caret: 1)).caretSplitsWord)
        // caret at end of a partial word (nothing after) is fine to complete
        XCTAssertFalse(CompletionContext(state: state("weath", caret: 5)).caretSplitsWord)
    }

    func testCacheKeyDependsOnText() {
        let a = CompletionContext(state: state("Hello", caret: 5))
        let b = CompletionContext(state: state("Hellp", caret: 5))
        XCTAssertNotEqual(a.cacheKey, b.cacheKey)
    }
}
