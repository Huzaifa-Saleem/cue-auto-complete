import XCTest
@testable import Cue

final class LRUCacheTests: XCTestCase {

    func testStoreAndRetrieve() {
        let cache = LRUCache<String, Int>(capacity: 2)
        cache.set(1, forKey: "a")
        XCTAssertEqual(cache.value(forKey: "a"), 1)
        XCTAssertNil(cache.value(forKey: "missing"))
    }

    func testEvictsLeastRecentlyUsed() {
        let cache = LRUCache<String, Int>(capacity: 2)
        cache.set(1, forKey: "a")
        cache.set(2, forKey: "b")
        _ = cache.value(forKey: "a")     // "a" is now most-recently used
        cache.set(3, forKey: "c")        // should evict "b"
        XCTAssertEqual(cache.value(forKey: "a"), 1)
        XCTAssertNil(cache.value(forKey: "b"))
        XCTAssertEqual(cache.value(forKey: "c"), 3)
    }

    func testUpdateExistingKey() {
        let cache = LRUCache<String, Int>(capacity: 2)
        cache.set(1, forKey: "a")
        cache.set(9, forKey: "a")
        XCTAssertEqual(cache.value(forKey: "a"), 9)
    }
}

final class PromptsTests: XCTestCase {

    func testSanitizeStripsLeadingNewline() {
        XCTAssertEqual(Prompts.sanitize("\nhello"), "hello")
    }

    func testSanitizeStripsWrappingQuotes() {
        XCTAssertEqual(Prompts.sanitize("\"hello\""), "hello")
    }

    func testSanitizePreservesLeadingSpace() {
        XCTAssertEqual(Prompts.sanitize(" world"), " world")
    }

    func testSystemPromptMentionsAppContextAndSuffix() {
        let ctx = CompletionContext(state: FocusedTextState(
            value: "hey team", selectedRange: CFRange(location: 8, length: 0),
            caretRect: nil, role: "AXTextArea", bundleID: "com.tinyspeck.slackmacgap"))
        let prompt = Prompts.system(for: ctx)
        XCTAssertTrue(prompt.contains("team-chat"), "Slack should map to a chat hint")
    }
}

final class AppContextHintTests: XCTestCase {

    func testMappings() {
        XCTAssertEqual(AppContextHint.describe("com.tinyspeck.slackmacgap", role: ""), "a casual team-chat message")
        XCTAssertEqual(AppContextHint.describe("com.apple.mail", role: ""), "an email, in a professional but friendly tone")
        XCTAssertEqual(AppContextHint.describe("com.microsoft.VSCode", role: ""), "code or a code comment")
        XCTAssertEqual(AppContextHint.describe("com.apple.Terminal", role: ""), "a shell command")
        XCTAssertEqual(AppContextHint.describe("com.unknown.app", role: ""), "text")
        XCTAssertEqual(AppContextHint.describe(nil, role: ""), "text")
    }
}

final class StripEchoTests: XCTestCase {
    func testStripsEchoedPrefix() {
        XCTAssertEqual(Prompts.stripEcho("Once it's live, I'll watch", given: "Once it's live "), ", I'll watch")
    }
    func testNoOverlapUnchanged() {
        XCTAssertEqual(Prompts.stripEcho(" world", given: "Hello"), " world")
    }
    func testShortOverlapNotStripped() {
        // "is " overlap is < 6 chars → leave it
        XCTAssertEqual(Prompts.stripEcho("is a test", given: "This "), "is a test")
    }
}
