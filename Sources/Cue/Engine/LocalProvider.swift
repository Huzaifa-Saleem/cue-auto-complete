import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// On-device completion provider backed by Apple's FoundationModels — the
/// ~3B Apple Intelligence model. No network, no API key, fully private, and
/// effectively instant because the model is pre-resident. Available on macOS 26
/// when Apple Intelligence is enabled on supported (Apple Silicon) hardware.
final class LocalProvider: CompletionProvider {

    let displayName = "On-device (Apple)"
    // Present final-only: on-device generation is fast, and without logprobs the
    // gate's structural check only runs on the final value — revealing partials
    // would paint text that the final check may then reject (show-then-hide).
    var revealPartials: Bool { false }

    /// Result of checking whether the on-device model can be used right now.
    enum Availability: Equatable {
        case available
        case unavailable(String)
    }

    private var warmSession: Any?

    // MARK: - Availability

    static var availability: Availability {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return .available
            case .unavailable(let reason):
                switch reason {
                case .deviceNotEligible:
                    return .unavailable("This Mac doesn't support Apple Intelligence.")
                case .appleIntelligenceNotEnabled:
                    return .unavailable("Turn on Apple Intelligence in System Settings.")
                case .modelNotReady:
                    return .unavailable("The on-device model is still downloading.")
                @unknown default:
                    return .unavailable("The on-device model is unavailable.")
                }
            }
        }
        #endif
        return .unavailable("Requires macOS 26 with Apple Intelligence.")
    }

    static var isAvailable: Bool {
        availability == .available
    }

    /// Warm the model so the first completion is fast. Safe to call repeatedly.
    func prewarm() {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *), Self.isAvailable {
            let session = LanguageModelSession(instructions: Prompts.base)
            session.prewarm()
            warmSession = session
        }
        #endif
    }

    // MARK: - Completion

    func stream(_ context: CompletionContext) -> AsyncThrowingStream<Suggestion, Error> {
        let prompt = Prompts.user(context)
        let profile = AppContextHint.profile(context.appBundleID, role: context.elementRole,
                                             windowTitle: context.windowTitle)
        return AsyncThrowingStream { continuation in
            let task = Task {
                #if canImport(FoundationModels)
                if #available(macOS 26.0, *) {
                    do {
                        // A fresh, stateless session per request avoids transcript
                        // growth (and the 4k-token context limit) across edits.
                        let session = LanguageModelSession(instructions: Prompts.system(for: context))
                        let options = GenerationOptions(temperature: max(profile.temperature, 0.1),
                                                        maximumResponseTokens: profile.maxTokens)
                        for try await snapshot in session.streamResponse(to: Prompt(prompt), options: options) {
                            if Task.isCancelled { break }
                            let text = Prompts.stripEcho(
                                Prompts.sanitize(snapshot.content, allowMultiline: profile.allowMultiline),
                                given: context.textBeforeCaret)
                            // On-device model exposes no logprobs → confidence nil.
                            continuation.yield(Suggestion(text: text, confidence: nil))
                        }
                        continuation.finish()
                    } catch {
                        continuation.finish(throwing: error)
                    }
                    return
                }
                #endif
                continuation.finish(throwing: CueError.badResponse)
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
