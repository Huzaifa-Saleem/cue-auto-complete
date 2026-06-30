import Foundation

/// Logic for "typing into" a visible suggestion: if what the user just typed is
/// the start of the current suggestion, the suggestion shrinks by that much
/// instead of being dismissed — so accepting word-by-word feels instant and
/// needs no new request.
enum PrefixAccept {
    /// If `typed` continues `suggestion`, return the remaining suggestion
    /// (possibly empty, meaning fully consumed). Otherwise nil (not a match).
    static func remainder(suggestion: String, typed: String) -> String? {
        guard !typed.isEmpty, suggestion.hasPrefix(typed) else { return nil }
        return String(suggestion.dropFirst(typed.count))
    }
}
