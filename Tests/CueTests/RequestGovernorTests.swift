import XCTest
@testable import Cue

final class RequestGovernorTests: XCTestCase {

    func testAllowsUnderCap() {
        let g = RequestGovernor()
        XCTAssertTrue(g.allow(now: Date()))
    }

    func testRateCap() {
        let g = RequestGovernor()
        let now = Date()
        for _ in 0..<60 { _ = g.allow(now: now) }
        XCTAssertFalse(g.allow(now: now), "61st request in a minute should be blocked")
        // A minute later, the window clears.
        XCTAssertTrue(g.allow(now: now.addingTimeInterval(61)))
    }

    func testBadKeyOpensIndefinitely() {
        let g = RequestGovernor()
        let now = Date()
        g.note(status: 401, retryAfter: nil, now: now)
        XCTAssertFalse(g.allow(now: now))
        XCTAssertFalse(g.allow(now: now.addingTimeInterval(3600)))
        XCTAssertNotNil(g.pausedReason)
        g.clear()
        XCTAssertTrue(g.allow(now: now.addingTimeInterval(3601)))
        XCTAssertNil(g.pausedReason)
    }

    func testRateLimitHonorsRetryAfter() {
        let g = RequestGovernor()
        let now = Date()
        g.note(status: 429, retryAfter: 20, now: now)
        XCTAssertFalse(g.allow(now: now.addingTimeInterval(10)))
        XCTAssertTrue(g.allow(now: now.addingTimeInterval(21)), "recovers after retry-after")
        XCTAssertNil(g.pausedReason, "transient pause clears on recovery")
    }

    func testModelUnavailableOpens() {
        let g = RequestGovernor()
        g.note(status: 404, retryAfter: nil)
        XCTAssertFalse(g.allow())
        XCTAssertEqual(g.pausedReason, "Cue paused — model unavailable")
    }
}
