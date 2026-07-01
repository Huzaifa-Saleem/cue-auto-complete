import Foundation

/// The single place that decides whether a returned completion is good enough to
/// show. Runs deterministic rules (dedup, echo, punctuation, length) always, and
/// a logprobs-based confidence check on the final value. Precision-first: when in
/// doubt, suppress.
enum SuggestionGate {
    static let minVisibleChars = 2
    static let maxChars = 100
    static let echoTailWindow = 80
    static let echoMinLen = 4
    static let contextEchoMin = 8
    static let deletionOverlapMin = 3

    // Confidence thresholds (calibrate against logged logprobs before locking).
    static let minMeanProb = 0.40
    static let shortMinMeanProb = 0.55   // stricter for very short completions
    static let shortTokenCutoff = 2
    static let minTokenLogprob = -4.0

    struct Verdict: Equatable {
        let text: String?     // nil = suppress
        let reason: String
    }

    static func evaluate(
        _ raw: String,
        context c: CompletionContext,
        confidence: Confidence?,
        isFinal: Bool,
        strictNoConfidence: Bool,
        dismissedForKey: String? = nil,
        deletionBuffer: String = "",
        appMeanProbFloor: Double = 0
    ) -> Verdict {
        func reject(_ r: String) -> Verdict { .init(text: nil, reason: r) }

        var s = raw
        if s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return reject("empty") }

        // Avoid a double space if the user already typed a trailing one.
        if c.textBeforeCaret.last == " ", s.first == " " { s.removeFirst() }

        // Length cap, trimmed to a word boundary.
        if s.count > maxChars {
            let cut = s.prefix(maxChars)
            s = cut.lastIndex(of: " ").map { String(cut[..<$0]) } ?? String(cut)
        }

        let t = s.trimmingCharacters(in: .whitespaces)
        let tl = t.lowercased()
        if t.count < minVisibleChars { return reject("too-short") }
        if t.allSatisfy({ $0.isPunctuation || $0.isSymbol }) { return reject("punct-only") }
        if c.textBeforeCaret.last == " ", let f = t.first, ",;:).!?".contains(f) { return reject("dangling-punct") }

        // Duplicates what already follows the caret.
        let after = c.textAfterCaret.trimmingCharacters(in: .whitespaces).lowercased()
        if !after.isEmpty, after.hasPrefix(tl) || tl.hasPrefix(after) { return reject("dup-after") }

        // Restates text the user just typed.
        if t.count >= echoMinLen,
           String(c.textBeforeCaret.suffix(echoTailWindow)).lowercased().contains(tl) { return reject("echo-typed") }

        // Re-suggests something the user just deleted.
        if deletionBuffer.count >= deletionOverlapMin,
           deletionBuffer.lowercased().hasSuffix(String(tl.prefix(deletionOverlapMin))) { return reject("re-deleted") }

        // Echoes recent history or on-screen text verbatim.
        if t.count >= contextEchoMin {
            if c.recentHistory.contains(where: { $0.lowercased().contains(tl) }) { return reject("echo-history") }
            if let scr = c.screenContext?.lowercased(), scr.contains(tl) { return reject("echo-screen") }
        }

        // The exact thing the user just dismissed.
        if let d = dismissedForKey, d.lowercased() == tl { return reject("just-dismissed") }

        if isFinal {
            if let cf = confidence, cf.tokenCount > 0 {
                let bar = max(cf.tokenCount <= shortTokenCutoff ? shortMinMeanProb : minMeanProb, appMeanProbFloor)
                if cf.meanProb < bar { return reject("low-conf-mean") }
                if cf.minLogprob < minTokenLogprob { return reject("low-conf-token") }
            } else if strictNoConfidence {
                // No logprobs (gpt-5.x / local): fall back to a conservative
                // structural heuristic — short, cleanly-terminated only.
                let words = t.split(separator: " ").count
                let endsClean = t.last.map { $0.isLetter || $0.isNumber || ".,!?;:)]}".contains($0) } ?? false
                if words > 8 || !endsClean { return reject("no-conf-unsafe") }
            }
        }

        return .init(text: s.isEmpty ? nil : s, reason: "ok")
    }
}
