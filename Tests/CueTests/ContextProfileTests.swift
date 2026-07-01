import XCTest
@testable import Cue

final class ContextProfileTests: XCTestCase {
    func testChatIsShortSingleLine() {
        let p = AppContextHint.profile("com.tinyspeck.slackmacgap", role: "", windowTitle: nil)
        XCTAssertEqual(p.maxTokens, 18)
        XCTAssertFalse(p.allowMultiline)
        XCTAssertEqual(p.stop, ["\n"])
    }

    func testCodeIsLongMultiline() {
        let p = AppContextHint.profile("com.microsoft.VSCode", role: "", windowTitle: "main.py")
        XCTAssertEqual(p.maxTokens, 80)
        XCTAssertTrue(p.allowMultiline)
        XCTAssertTrue(p.stop.isEmpty)
    }

    func testShellIsDeterministic() {
        let p = AppContextHint.profile("com.apple.Terminal", role: "", windowTitle: nil)
        XCTAssertEqual(p.temperature, 0.0)
        XCTAssertFalse(p.allowMultiline)
    }

    func testGenericFallback() {
        let p = AppContextHint.profile("com.unknown.app", role: "", windowTitle: nil)
        XCTAssertEqual(p.maxTokens, 24)
        XCTAssertEqual(p.toneClause, "text")
    }
}

final class StripEchoBoundaryTests: XCTestCase {
    func testKeepsWordAfterEchoedWord() {
        // "I'll follow " echoed as "follow up" → keep " up"
        XCTAssertEqual(Prompts.stripEcho("follow up", given: "I'll follow "), " up")
    }

    func testDoesNotSplitAWord() {
        // "de" + "december" must NOT become "cember" (letter-letter boundary)
        XCTAssertEqual(Prompts.stripEcho("december", given: "de"), "december")
    }

    func testThreeCharBoundaryStrips() {
        XCTAssertEqual(Prompts.stripEcho("the cat", given: "the "), " cat")
    }

    func testMultilineSanitizeKeepsNewlines() {
        XCTAssertEqual(Prompts.sanitize("a\nb", allowMultiline: true), "a\nb")
        XCTAssertEqual(Prompts.sanitize("a\nb", allowMultiline: false), "a")
    }
}
