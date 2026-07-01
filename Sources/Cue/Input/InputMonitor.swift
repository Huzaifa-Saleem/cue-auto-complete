import AppKit
import CoreGraphics

/// A global keyboard event tap.
///
/// `InputMonitor` watches `keyDown` (and modifier) events across every app via a
/// `CGEventTap`. It never blocks inside the tap callback — it forwards a compact
/// description to `onKeyDown` and lets the orchestrator decide what to do (e.g.
/// schedule a debounced completion request). The handler returns `true` to
/// *swallow* the event, which later phases use to capture Tab/Esc while a
/// suggestion is visible.
///
/// Requires Input Monitoring permission; `start()` returns `false` if the tap
/// cannot be created (typically because permission has not been granted yet).
final class InputMonitor {

    struct KeyEvent {
        let keyCode: CGKeyCode
        let flags: CGEventFlags
        /// The characters this key would type, if any (nil for navigation/control keys).
        let characters: String?
    }

    /// Return `true` to consume the event (prevent it reaching the app).
    var onKeyDown: ((KeyEvent) -> Bool)?

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    /// The tap is only truly "running" if it exists AND the OS hasn't disabled it
    /// (which happens on sleep/wake and some security events).
    var isRunning: Bool {
        guard let tap = eventTap else { return false }
        return CGEvent.tapIsEnabled(tap: tap)
    }

    /// Make sure the tap exists and is enabled — creating it if needed, or
    /// re-enabling it if the OS silently disabled it. Called by the watchdog and
    /// on wake/session-active.
    func ensureEnabled() {
        if let tap = eventTap {
            if !CGEvent.tapIsEnabled(tap: tap) {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
        } else {
            _ = start()
        }
    }

    @discardableResult
    func start() -> Bool {
        guard eventTap == nil else { return true }

        let mask = (1 << CGEventType.keyDown.rawValue)
        let refcon = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: { _, type, event, refcon in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                let monitor = Unmanaged<InputMonitor>.fromOpaque(refcon).takeUnretainedValue()
                return monitor.handle(type: type, event: event)
            },
            userInfo: refcon
        ) else {
            Log.debug("input", "CGEvent.tapCreate failed — Input Monitoring not granted?")
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        eventTap = tap
        runLoopSource = source
        Log.debug("input", "event tap installed")
        return true
    }

    func stop() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
    }

    // MARK: - Tap callback

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // The system disables a tap that takes too long or on certain user input;
        // re-enable it so we keep receiving events.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        guard type == .keyDown else {
            return Unmanaged.passUnretained(event)
        }

        // Ignore events we synthesized ourselves (text injection) so we don't
        // recursively trigger on our own output.
        if event.getIntegerValueField(.eventSourceUserData) == InjectionMarker.sentinel {
            return Unmanaged.passUnretained(event)
        }

        let keyCode = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
        let keyEvent = KeyEvent(
            keyCode: keyCode,
            flags: event.flags,
            characters: Self.characters(from: event)
        )

        let swallow = onKeyDown?(keyEvent) ?? false
        return swallow ? nil : Unmanaged.passUnretained(event)
    }

    private static func characters(from event: CGEvent) -> String? {
        var length = 0
        var buffer = [UniChar](repeating: 0, count: 4)
        event.keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &length, unicodeString: &buffer)
        guard length > 0 else { return nil }
        return String(utf16CodeUnits: buffer, count: length)
    }
}
