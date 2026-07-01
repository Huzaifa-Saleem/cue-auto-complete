import Foundation
import WhisperKit

/// Local, private speech-to-text. Records the microphone and transcribes with an
/// on-device Whisper model (WhisperKit / CoreML). The model is downloaded once on
/// first use and cached; nothing is sent to any server.
final class VoiceService {

    let recorder = AudioRecorder()
    var modelName = "base.en"

    private var whisper: WhisperKit?
    private var loadTask: Task<WhisperKit, Error>?

    var isModelReady: Bool { whisper != nil }

    func requestPermission() async -> Bool {
        await recorder.requestPermission()
    }

    // MARK: - Model

    /// Kick off (idempotently) downloading + loading the model in the background,
    /// so the first dictation is fast.
    func prepareModel() {
        guard loadTask == nil, whisper == nil else { return }
        let name = modelName
        loadTask = Task.detached(priority: .utility) {
            try await WhisperKit(model: name, verbose: false, logLevel: .error)
        }
    }

    private func model() async throws -> WhisperKit {
        if let whisper { return whisper }
        if loadTask == nil { prepareModel() }
        do {
            let loaded = try await loadTask!.value
            whisper = loaded
            return loaded
        } catch {
            loadTask = nil          // allow a retry on the next attempt
            throw error
        }
    }

    // MARK: - Recording + transcription

    var isRecording: Bool { recorder.isRecording }

    func startRecording() throws {
        try recorder.start()
    }

    /// Stop recording and transcribe. Returns cleaned text (may be empty).
    func stopAndTranscribe() async throws -> String {
        guard let url = recorder.stop() else { return "" }
        defer { try? FileManager.default.removeItem(at: url) }
        let whisper = try await model()
        let results: [TranscriptionResult] = try await whisper.transcribe(audioPath: url.path)
        let text = results.map { $0.text }.joined(separator: " ")
        return Self.clean(text)
    }

    func cancel() {
        recorder.cancel()
    }

    /// Strip Whisper's special tokens/markers and surrounding whitespace.
    static func clean(_ text: String) -> String {
        var t = text
        // Remove Whisper markers like [BLANK_AUDIO], (silence), <|...|>.
        for pattern in ["\\[[^\\]]*\\]", "\\([^\\)]*\\)", "<\\|[^>]*\\|>"] {
            t = t.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        // Collapse the whitespace those removals may leave behind.
        t = t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
