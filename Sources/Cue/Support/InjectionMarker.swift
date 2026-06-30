import Foundation

/// A sentinel value stamped on the `eventSourceUserData` field of events that
/// Cue synthesizes itself, so the input tap can distinguish them from real user
/// keystrokes and avoid a feedback loop.
enum InjectionMarker {
    static let sentinel: Int64 = 0x6375_6500_0001   // "cue\0\0\1"
}
