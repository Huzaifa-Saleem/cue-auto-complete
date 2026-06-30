import XCTest
@testable import Cue

final class PrefixAcceptTests: XCTestCase {

    func testMatchShrinksSuggestion() {
        XCTAssertEqual(PrefixAccept.remainder(suggestion: " world", typed: " "), "world")
        XCTAssertEqual(PrefixAccept.remainder(suggestion: "hello", typed: "h"), "ello")
    }

    func testFullConsumptionReturnsEmpty() {
        XCTAssertEqual(PrefixAccept.remainder(suggestion: "x", typed: "x"), "")
    }

    func testNonMatchReturnsNil() {
        XCTAssertNil(PrefixAccept.remainder(suggestion: "hello", typed: "j"))
        XCTAssertNil(PrefixAccept.remainder(suggestion: "hello", typed: "H")) // case-sensitive
    }

    func testEmptyTypedReturnsNil() {
        XCTAssertNil(PrefixAccept.remainder(suggestion: "hello", typed: ""))
    }

    func testMultiCharTyped() {
        XCTAssertEqual(PrefixAccept.remainder(suggestion: "function", typed: "fun"), "ction")
    }
}
