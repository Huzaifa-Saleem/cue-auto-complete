import Foundation

/// A confidence signal derived from the model's per-token logprobs. Higher
/// `meanProb` = the model was more certain, so the suggestion is less likely to
/// be a fluent-but-wrong hallucination.
struct Confidence: Equatable {
    let avgLogprob: Double
    let minLogprob: Double
    let tokenCount: Int

    /// Geometric-mean token probability in [0, 1].
    var meanProb: Double { exp(avgLogprob) }
}

/// A streamed completion value: the cumulative text so far, plus a confidence
/// score on the final value (nil for partials, and for models that don't return
/// logprobs — gpt-5.x reasoning models and the on-device model).
struct Suggestion: Equatable {
    var text: String
    var confidence: Confidence?
}
