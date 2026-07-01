import Foundation

/// Decides *when* to spend a completion request. Two phases:
///  • `decideFast` runs in the event-tap for every keystroke (no AX/network):
///    filters out chords, deletions, navigation, submits, and enforces an
///    accept-cooldown and a hard rate floor between billed requests.
///  • `decideContext` runs after the AX/shadow read: requires enough context and
///    a clear right-context, and blocks mid-word/mid-line requests.
///
/// The bias is precision-first: skip when unsure rather than fire a noisy,
/// billable request.
struct TriggerPolicy {
    var acceptCooldown: TimeInterval = 0.6   // don't re-suggest right after accepting
    var minInterval: TimeInterval = 0.6      // hard floor between billed requests
    var wordDebounce: TimeInterval = 0.18    // driven by settings.debounceMs
    var boundaryDebounce: TimeInterval = 0.10

    var minContextChars = 3
    var minWordPrefix = 2

    // MARK: - Phase A (in the tap)

    struct FastInput {
        let kind: EditKind
        let isChord: Bool
        let timeSinceAccept: TimeInterval
        let timeSinceRequest: TimeInterval
    }

    enum FastDecision: Equatable {
        case request(debounce: TimeInterval)
        case skip(String)
    }

    func decideFast(_ i: FastInput) -> FastDecision {
        if i.isChord { return .skip("chord") }
        switch i.kind {
        case .delete, .navigate, .submit, .ignore:
            return .skip("\(i.kind)")
        case .insertBoundary, .insertWord:
            break
        }
        let base = (i.kind == .insertBoundary) ? boundaryDebounce : wordDebounce
        // During the accept-cooldown / rate floor, don't drop the edit — stretch
        // the debounce so it fires once, right after the floor, at the next pause.
        if i.timeSinceAccept < acceptCooldown {
            return .request(debounce: max(base, acceptCooldown - i.timeSinceAccept + 0.02))
        }
        if i.timeSinceRequest < minInterval {
            return .request(debounce: max(base, minInterval - i.timeSinceRequest + 0.02))
        }
        return .request(debounce: base)
    }

    // MARK: - Phase B (after the read)

    struct ContextInput {
        let nonWhitespaceCount: Int
        let currentWordLen: Int
        let rightContextIsClear: Bool
        let lastCharIsBoundary: Bool
    }

    enum ContextDecision: Equatable {
        case request
        case skip(String)
    }

    func decideContext(_ i: ContextInput) -> ContextDecision {
        if !i.rightContextIsClear { return .skip("mid-line") }
        if i.nonWhitespaceCount < minContextChars { return .skip("too-short") }
        if !i.lastCharIsBoundary, i.currentWordLen < minWordPrefix { return .skip("word-too-short") }
        return .request
    }
}
