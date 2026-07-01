import XCTest
@testable import Cue

final class SessionHistoryTests: XCTestCase {

    func testExtendingSameThoughtIsOneEntry() {
        let h = SessionHistory()
        h.update(app: "a", textBeforeCaret: "Hello")
        h.update(app: "a", textBeforeCaret: "Hello wor")
        h.update(app: "a", textBeforeCaret: "Hello world")
        h.flush()
        XCTAssertEqual(h.recent(), ["Hello world"])
    }

    func testDivergingCommitsPreviousThought() {
        let h = SessionHistory()
        h.update(app: "a", textBeforeCaret: "First thing")
        h.update(app: "a", textBeforeCaret: "Second unrelated line")
        // The first thought should have been committed on divergence.
        XCTAssertEqual(h.recent(), ["First thing"])
    }

    func testAppSwitchFlushes() {
        let h = SessionHistory()
        h.update(app: "a", textBeforeCaret: "in app a")
        h.update(app: "b", textBeforeCaret: "in app b")
        XCTAssertEqual(h.recent(), ["in app a"])
    }

    func testShortEntriesIgnored() {
        let h = SessionHistory()
        h.update(app: "a", textBeforeCaret: "ok")
        h.flush()
        XCTAssertTrue(h.recent().isEmpty)
    }

    func testCapsToEightEntries() {
        let h = SessionHistory()
        for i in 0..<12 {
            h.update(app: "a", textBeforeCaret: "distinct thought number \(i)")
            h.flush()
        }
        XCTAssertEqual(h.recent(limit: 100).count, 8)
        XCTAssertEqual(h.recent(limit: 100).last, "distinct thought number 11")
    }
}
