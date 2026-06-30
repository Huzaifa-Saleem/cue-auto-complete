import XCTest
@testable import Cue

final class TextInjectorChunkingTests: XCTestCase {

    func testChunkEndStopsAtMaxLength() {
        let units = Array("abcdef".utf16)
        XCTAssertEqual(TextInjector.chunkEnd(units: units, start: 0, maxLength: 3), 3)
    }

    func testChunkEndStopsAtArrayEnd() {
        let units = Array("ab".utf16)
        XCTAssertEqual(TextInjector.chunkEnd(units: units, start: 0, maxLength: 10), 2)
    }

    func testChunkEndDoesNotSplitSurrogatePair() {
        // "ab" + "😀" (a surrogate pair). With maxLength 3 the boundary would
        // fall between the high and low surrogate; it must back up to 2.
        let units = Array("ab😀".utf16)        // [a, b, D83D, DE00]
        let end = TextInjector.chunkEnd(units: units, start: 0, maxLength: 3)
        XCTAssertEqual(end, 2)
        // The next chunk then contains the full pair.
        XCTAssertEqual(TextInjector.chunkEnd(units: units, start: 2, maxLength: 3), 4)
    }

    func testReassemblingChunksPreservesString() {
        let original = "Hi 😀 there 🎉 world 🚀 done"
        let units = Array(original.utf16)
        var pieces: [UniChar] = []
        var i = 0
        while i < units.count {
            let end = TextInjector.chunkEnd(units: units, start: i, maxLength: 4)
            pieces.append(contentsOf: units[i..<end])
            i = end
        }
        XCTAssertEqual(String(utf16CodeUnits: pieces, count: pieces.count), original)
    }
}
