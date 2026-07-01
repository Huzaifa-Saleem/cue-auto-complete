import XCTest
import CoreGraphics
import Foundation
@testable import Cue

final class SuggestionGateTests: XCTestCase {

    private func ctx(before: String, after: String = "", history: [String] = [], screen: String? = nil) -> CompletionContext {
        var c = CompletionContext(state: FocusedTextState(
            value: before + after,
            selectedRange: CFRange(location: before.utf16.count, length: 0),
            caretRect: nil, role: "AXTextArea", bundleID: "com.test"))
        c.recentHistory = history
        c.screenContext = screen
        return c
    }

    private func conf(_ meanProb: Double, _ minLP: Double, _ n: Int) -> Confidence {
        Confidence(avgLogprob: log(meanProb), minLogprob: minLP, tokenCount: n)
    }

    private func eval(_ raw: String, _ c: CompletionContext, conf: Confidence? = nil,
                      isFinal: Bool = true, strict: Bool = false,
                      dismissed: String? = nil, deletions: String = "") -> SuggestionGate.Verdict {
        SuggestionGate.evaluate(raw, context: c, confidence: conf, isFinal: isFinal,
                                strictNoConfidence: strict, dismissedForKey: dismissed, deletionBuffer: deletions)
    }

    func testDeterministicRejections() {
        XCTAssertNil(eval("   ", ctx(before: "hi ")).text)                       // empty
        XCTAssertNil(eval(".", ctx(before: "hi ")).text)                        // punct-only
        XCTAssertNil(eval(",bar", ctx(before: "foo ")).text)                    // dangling after space
        XCTAssertNil(eval("world", ctx(before: "Hello ", after: "world")).text) // dup-after
        XCTAssertNil(eval("quick brown", ctx(before: "the quick brown fox ")).text) // echo-typed
        XCTAssertNil(eval("meeting notes", ctx(before: "x ", history: ["the meeting notes are"])).text) // echo-history
        XCTAssertNil(eval("done", ctx(before: "done"), dismissed: "done").text) // just-dismissed
    }

    func testReDeleted() {
        // Deletion buffer ends with the suggestion's opening chars → likely
        // re-suggesting text the user just removed.
        XCTAssertNil(eval("redo the thing", ctx(before: "x "), deletions: "please red").text)
    }

    func testLengthCapAtWordBoundary() {
        let long = Array(repeating: "word", count: 40).joined(separator: " ")
        let v = eval(long, ctx(before: "x "))
        XCTAssertNotNil(v.text)
        XCTAssertLessThanOrEqual(v.text!.count, 100)
        XCTAssertFalse(v.text!.hasSuffix("wor")) // not cut mid-word
    }

    func testConfidence() {
        XCTAssertNotNil(eval("hello there", ctx(before: "say "), conf: conf(0.5, -1, 5)).text)
        XCTAssertNil(eval("hello there", ctx(before: "say "), conf: conf(0.3, -1, 5)).text)  // low mean
        XCTAssertNil(eval("ok", ctx(before: "say "), conf: conf(0.5, -1, 2)).text)           // short bar 0.55
        XCTAssertNil(eval("hello there", ctx(before: "say "), conf: conf(0.8, -5, 5)).text)  // bad token
    }

    func testStrictNoConfidence() {
        XCTAssertNotNil(eval("keep going", ctx(before: "say "), conf: nil, strict: true).text)
        XCTAssertNil(eval("this completion has far too many words to trust blindly here", ctx(before: "x "), conf: nil, strict: true).text)
        XCTAssertNil(eval("dangling (", ctx(before: "x "), conf: nil, strict: true).text)  // non-clean end
    }
}
