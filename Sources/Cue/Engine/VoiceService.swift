import Foundation
import WhisperKit

/// Local, private speech-to-text. Records the microphone and transcribes with an
/// on-device Whisper model (WhisperKit / CoreML). The model is downloaded once on
/// first use (with progress) and cached; nothing is sent to any server.
final class VoiceService: ObservableObject {
    static let shared = VoiceService()

    let recorder = AudioRecorder()
    var modelName = "base.en"

    /// nil when idle/ready; 0…1 while the model downloads.
    @Published var downloadProgress: Double?

    private var whisper: WhisperKit?
    private var loadTask: Task<WhisperKit, Error>?

    var isModelReady: Bool { whisper != nil }

    func requestPermission() async -> Bool {
        await recorder.requestPermission()
    }

    // MARK: - Model

    /// Idempotently download (with progress) + load the model in the background.
    func prepareModel() {
        guard loadTask == nil, whisper == nil else { return }
        let name = modelName
        loadTask = Task { [weak self] in
            await MainActor.run { self?.downloadProgress = 0 }
            let folder = try await WhisperKit.download(variant: name, progressCallback: { progress in
                Task { @MainActor in self?.downloadProgress = progress.fractionCompleted }
            })
            let whisper = try await WhisperKit(modelFolder: folder.path, verbose: false, logLevel: .error)
            await MainActor.run { self?.downloadProgress = nil }
            return whisper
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
            loadTask = nil
            await MainActor.run { downloadProgress = nil }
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

    /// Strip Whisper's special tokens/markers and collapse whitespace.
    static func clean(_ text: String) -> String {
        var t = text
        for pattern in ["\\[[^\\]]*\\]", "\\([^\\)]*\\)", "<\\|[^>]*\\|>"] {
            t = t.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        t = t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
