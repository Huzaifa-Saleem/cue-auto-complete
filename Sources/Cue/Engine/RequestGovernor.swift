import Foundation

/// A circuit breaker + rate limiter for completion requests. Main-thread only.
///
/// Prevents the "every keystroke pause fires a doomed/rate-amplifying request
/// forever" failure mode: a wrong key (401/403) or missing model (404) opens the
/// breaker until fixed, a 429 opens it for the server's `Retry-After`, and a hard
/// 60/min cap bounds cost regardless.
final class RequestGovernor {
    private var timestamps: [Date] = []
    private let maxPerMinute = 60
    private var breakerUntil = Date.distantPast
    private(set) var pausedReason: String?

    /// Whether a request may be sent now. Also expires a transient (429) pause.
    func allow(now: Date = Date()) -> Bool {
        if now < breakerUntil { return false }
        if breakerUntil != .distantPast && breakerUntil != .distantFuture {
            breakerUntil = .distantPast          // transient pause recovered
            pausedReason = nil
        }
        timestamps = timestamps.filter { now.timeIntervalSince($0) < 60 }
        guard timestamps.count < maxPerMinute else { return false }
        timestamps.append(now)
        return true
    }

    /// Record a failed HTTP status so the breaker can open appropriately.
    func note(status: Int, retryAfter: TimeInterval?, now: Date = Date()) {
        switch status {
        case 401, 403:
            breakerUntil = .distantFuture
            pausedReason = "Cue paused — check your API key"
        case 404:
            breakerUntil = .distantFuture
            pausedReason = "Cue paused — model unavailable"
        case 429:
            breakerUntil = now.addingTimeInterval(retryAfter ?? 30)
            pausedReason = "Rate limited — pausing briefly"
        default:
            break
        }
    }

    /// Clear the breaker (e.g. the user fixed the key).
    func clear() {
        breakerUntil = .distantPast
        pausedReason = nil
    }
}
