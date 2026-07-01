import AVFoundation

/// Records microphone input to a temporary file for transcription. Uses the
/// input node's native format; the transcriber resamples as needed.
final class AudioRecorder {
    private let engine = AVAudioEngine()
    private var file: AVAudioFile?
    private var url: URL?
    private(set) var isRecording = false

    /// Ask for microphone permission (returns current status if already decided).
    func requestPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .audio)
        default: return false
        }
    }

    var hasPermission: Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    /// Begin recording; returns the destination file URL.
    @discardableResult
    func start() throws -> URL {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("cue-dictation-\(UUID().uuidString).caf")

        let audioFile = try AVAudioFile(forWriting: destination, settings: format.settings)
        file = audioFile
        url = destination

        input.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
            try? self?.file?.write(from: buffer)
        }
        engine.prepare()
        try engine.start()
        isRecording = true
        return destination
    }

    /// Stop recording and return the recorded file (closed and flushed).
    @discardableResult
    func stop() -> URL? {
        guard isRecording else { return nil }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        file = nil          // closes/flushes the file
        isRecording = false
        return url
    }

    func cancel() {
        _ = stop()
        if let url { try? FileManager.default.removeItem(at: url) }
        url = nil
    }
}
