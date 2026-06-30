import AppKit
import CoreGraphics
@preconcurrency import ScreenCaptureKit
import Vision

/// Optional, opt-in "what's on screen" context. When enabled, Cue periodically
/// captures the display under the cursor and OCRs it (Vision), so completions can
/// reference recent on-screen text (e.g. the conversation above a chat box).
///
/// Designed to never slow a completion: `recentText()` returns whatever is in the
/// freshness cache *immediately* and triggers an async refresh in the background.
/// Requires Screen Recording permission; degrades to nil without it.
final class ScreenContextManager {

    private let ttl: TimeInterval = 3.0
    private let maxChars = 1500
    private var cache: (displayID: CGDirectDisplayID, text: String, time: Date)?
    private var refreshing = false

    static var hasPermission: Bool { CGPreflightScreenCaptureAccess() }

    @discardableResult
    static func requestPermission() -> Bool { CGRequestScreenCaptureAccess() }

    /// Cached OCR text for the active display, or nil. Kicks off a refresh when
    /// the cache is stale. Never blocks.
    func recentText() -> String? {
        guard Self.hasPermission else { return nil }
        let displayID = activeDisplayID()
        let now = Date()
        let fresh = cache.map { $0.displayID == displayID && now.timeIntervalSince($0.time) < ttl } ?? false
        if !fresh { refresh(displayID: displayID) }
        if let cache, cache.displayID == displayID { return cache.text }
        return nil
    }

    // MARK: - Refresh

    private func refresh(displayID: CGDirectDisplayID) {
        guard !refreshing else { return }
        refreshing = true
        Task { [weak self] in
            guard let self else { return }
            defer { self.refreshing = false }
            guard let image = await Self.captureDisplay(displayID) else { return }
            let text = String(await Self.recognizeText(in: image).prefix(self.maxChars))
            await MainActor.run {
                self.cache = (displayID, text, Date())
            }
        }
    }

    private func activeDisplayID() -> CGDirectDisplayID {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        let number = screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        return number?.uint32Value ?? CGMainDisplayID()
    }

    // MARK: - Capture + OCR

    private static func captureDisplay(_ displayID: CGDirectDisplayID) async -> CGImage? {
        guard #available(macOS 14.0, *) else { return nil }
        do {
            let content = try await SCShareableContent.current
            guard let display = content.displays.first(where: { $0.displayID == displayID })
                ?? content.displays.first else { return nil }
            let filter = SCContentFilter(display: display, excludingWindows: [])
            let config = SCStreamConfiguration()
            config.width = display.width
            config.height = display.height
            return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        } catch {
            Log.debug("screen", "capture failed: \(error.localizedDescription)")
            return nil
        }
    }

    static func recognizeText(in image: CGImage) async -> String {
        await withCheckedContinuation { continuation in
            let request = VNRecognizeTextRequest { request, _ in
                let lines = (request.results as? [VNRecognizedTextObservation])?
                    .compactMap { $0.topCandidates(1).first?.string } ?? []
                continuation.resume(returning: lines.joined(separator: "\n"))
            }
            request.recognitionLevel = .fast
            request.usesLanguageCorrection = false
            let handler = VNImageRequestHandler(cgImage: image, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(returning: "")
            }
        }
    }
}
