import XCTest
@testable import Cue

final class VoiceServiceTests: XCTestCase {
    func testStripsMarkers() {
        XCTAssertEqual(VoiceService.clean("[BLANK_AUDIO]"), "")
        XCTAssertEqual(VoiceService.clean(" Hello world. "), "Hello world.")
        XCTAssertEqual(VoiceService.clean("Hello <|endoftext|> world"), "Hello world")
        XCTAssertEqual(VoiceService.clean("(wind blowing) let's go"), "let's go")
    }

    func testCollapsesWhitespace() {
        XCTAssertEqual(VoiceService.clean("a   b\n\nc"), "a b c")
    }
}
