import XCTest
import CoreGraphics
@testable import Cue

final class ShadowBufferTests: XCTestCase {

    private func type(_ s: String, into buf: ShadowBuffer) {
        for ch in s { buf.apply(keyCode: 0, characters: String(ch), flags: []) }
    }

    func testTypingBuildsText() {
        let buf = ShadowBuffer()
        type("hello", into: buf)
        XCTAssertEqual(buf.textBeforeCaret, "hello")
    }

    func testBackspaceDeletes() {
        let buf = ShadowBuffer()
        type("helloo", into: buf)
        buf.apply(keyCode: 51, characters: nil, flags: [])   // backspace
        XCTAssertEqual(buf.textBeforeCaret, "hello")
    }

    func testReturnResets() {
        let buf = ShadowBuffer()
        type("ls -la", into: buf)
        buf.apply(keyCode: 36, characters: "\r", flags: [])  // Return
        XCTAssertEqual(buf.textBeforeCaret, "")
    }

    func testCommandChordResets() {
        let buf = ShadowBuffer()
        type("hello", into: buf)
        buf.apply(keyCode: 0, characters: "a", flags: [.maskCommand])  // Cmd-A
        XCTAssertEqual(buf.textBeforeCaret, "")
    }

    func testArrowMovesCaretForMidInsertion() {
        let buf = ShadowBuffer()
        type("hllo", into: buf)
        // move left 3 times to sit after 'h', then insert 'e'
        for _ in 0..<3 { buf.apply(keyCode: 123, characters: nil, flags: []) }
        buf.apply(keyCode: 0, characters: "e", flags: [])
        XCTAssertEqual(buf.textBeforeCaret, "he")
    }

    func testFunctionKeyScalarsNotInserted() {
        let buf = ShadowBuffer()
        // 0xF700 is NSUpArrowFunctionKey — must not be inserted as text.
        buf.apply(keyCode: 126, characters: "\u{F700}", flags: [])
        XCTAssertEqual(buf.textBeforeCaret, "")
    }

    func testRecordInsertedKeepsSync() {
        let buf = ShadowBuffer()
        type("wor", into: buf)
        buf.recordInserted("ld")   // accepted suggestion injected
        XCTAssertEqual(buf.textBeforeCaret, "world")
    }
}
