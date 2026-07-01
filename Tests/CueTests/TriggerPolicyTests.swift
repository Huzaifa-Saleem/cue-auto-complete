import XCTest
import CoreGraphics
@testable import Cue

final class EditKindTests: XCTestCase {
    func testClassification() {
        XCTAssertEqual(EditKind.classify(keyCode: 51, characters: nil), .delete)
        XCTAssertEqual(EditKind.classify(keyCode: 117, characters: nil), .delete)
        XCTAssertEqual(EditKind.classify(keyCode: 123, characters: nil), .navigate) // left arrow
        XCTAssertEqual(EditKind.classify(keyCode: 126, characters: nil), .navigate) // up arrow
        XCTAssertEqual(EditKind.classify(keyCode: 36, characters: "\r"), .submit)
        XCTAssertEqual(EditKind.classify(keyCode: 48, characters: "\t"), .ignore)   // tab
        XCTAssertEqual(EditKind.classify(keyCode: 53, characters: "\u{1b}"), .ignore) // esc
        XCTAssertEqual(EditKind.classify(keyCode: 49, characters: " "), .insertBoundary)
        XCTAssertEqual(EditKind.classify(keyCode: 47, characters: "."), .insertBoundary)
        XCTAssertEqual(EditKind.classify(keyCode: 30, characters: ")"), .insertBoundary)
        XCTAssertEqual(EditKind.classify(keyCode: 0, characters: "a"), .insertWord)
        XCTAssertEqual(EditKind.classify(keyCode: 0, characters: "7"), .insertWord)
    }
}

final class TriggerPolicyTests: XCTestCase {
    let policy = TriggerPolicy()

    private func fast(_ kind: EditKind, chord: Bool = false, sinceAccept: TimeInterval = 100, sinceReq: TimeInterval = 100) -> TriggerPolicy.FastDecision {
        policy.decideFast(.init(kind: kind, isChord: chord, timeSinceAccept: sinceAccept, timeSinceRequest: sinceReq))
    }

    func testFastRequestsOnInsert() {
        if case .request = fast(.insertWord) {} else { XCTFail("word should request") }
        if case .request = fast(.insertBoundary) {} else { XCTFail("boundary should request") }
    }

    func testFastSkips() {
        for k in [EditKind.delete, .navigate, .submit, .ignore] {
            if case .skip = fast(k) {} else { XCTFail("\(k) should skip") }
        }
        if case .skip = fast(.insertWord, chord: true) {} else { XCTFail("chord should skip") }
    }

    func testCooldownAndFloorDeferRatherThanDrop() {
        // Within the accept-cooldown / rate floor, an insert still schedules a
        // request, just deferred until after the floor (so the last edit fires).
        if case .request(let d) = fast(.insertWord, sinceAccept: 0.1) {
            XCTAssertGreaterThan(d, 0.4)
        } else { XCTFail("accept-cooldown should defer, not skip") }
        if case .request(let d) = fast(.insertWord, sinceReq: 0.1) {
            XCTAssertGreaterThan(d, 0.4)
        } else { XCTFail("rate-floor should defer, not skip") }
    }

    func testBoundaryFasterThanWord() {
        guard case .request(let bd) = fast(.insertBoundary),
              case .request(let wd) = fast(.insertWord) else { return XCTFail() }
        XCTAssertLessThanOrEqual(bd, wd)
    }

    private func ctx(nws: Int, word: Int, clear: Bool, boundary: Bool) -> TriggerPolicy.ContextDecision {
        policy.decideContext(.init(nonWhitespaceCount: nws, currentWordLen: word, rightContextIsClear: clear, lastCharIsBoundary: boundary))
    }

    func testContextGate() {
        if case .request = ctx(nws: 10, word: 4, clear: true, boundary: false) {} else { XCTFail("should request") }
        if case .skip("mid-line") = ctx(nws: 10, word: 4, clear: false, boundary: false) {} else { XCTFail("mid-line") }
        if case .skip("too-short") = ctx(nws: 2, word: 2, clear: true, boundary: true) {} else { XCTFail("too-short") }
        if case .skip("word-too-short") = ctx(nws: 10, word: 1, clear: true, boundary: false) {} else { XCTFail("word-too-short") }
        // boundary char (space) with a short current word is fine (word len irrelevant)
        if case .request = ctx(nws: 10, word: 0, clear: true, boundary: true) {} else { XCTFail("boundary ok") }
    }
}
