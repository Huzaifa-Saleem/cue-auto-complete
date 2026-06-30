import AppKit
import Carbon.HIToolbox

/// Inserts accepted suggestion text into whatever app is focused.
///
/// Primary strategy: synthesize Unicode key events via
/// `CGEvent.keyboardSetUnicodeString`, posted to `.cghidEventTap`. This works
/// across native, Electron, browser, and terminal targets (the AX write path and
/// pasteboard fallback are added later for edge cases). Injection is skipped when
/// Secure Event Input is active (password fields), where synthesis is blocked.
///
/// Injected events are tagged with `InjectionMarker.sentinel` so our own event
/// tap can ignore them and avoid a feedback loop.
final class TextInjector {

    private let queue = DispatchQueue(label: "io.infinitygames.cue.injector")
    private let chunkSize = 18
    private let interChunkDelayMicros: UInt32 = 3_000

    /// Whether injection is currently possible (no secure input session).
    var canInject: Bool { !IsSecureEventInputEnabled() }

    /// Insert `text` at the current caret. Runs asynchronously off the main thread.
    func insert(_ text: String) {
        guard !text.isEmpty else { return }
        guard canInject else {
            Log.debug("inject", "skipped — secure event input active")
            return
        }
        queue.async { [chunkSize, interChunkDelayMicros] in
            let units = Array(text.utf16)
            var index = 0
            while index < units.count {
                let end = min(index + chunkSize, units.count)
                let chunk = Array(units[index..<end])
                Self.post(chunk, keyDown: true)
                Self.post(chunk, keyDown: false)
                index = end
                if index < units.count {
                    usleep(interChunkDelayMicros)
                }
            }
        }
    }

    private static func post(_ unicode: [UniChar], keyDown: Bool) {
        let source = CGEventSource(stateID: .privateState)
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: keyDown) else { return }
        event.flags = []
        unicode.withUnsafeBufferPointer { buffer in
            event.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: buffer.baseAddress)
        }
        event.setIntegerValueField(.eventSourceUserData, value: InjectionMarker.sentinel)
        event.post(tap: .cghidEventTap)
    }
}
