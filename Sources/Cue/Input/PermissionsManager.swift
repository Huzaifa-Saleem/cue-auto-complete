import AppKit
import ApplicationServices
import IOKit.hid

/// Tracks and requests the two privacy permissions Cue needs:
///   • Accessibility   — to read the focused text field and caret position.
///   • Input Monitoring — to observe keystrokes via a CGEventTap.
///
/// Neither can be granted programmatically; the OS shows a prompt and the user
/// must flip the switch in System Settings. These helpers trigger the prompts
/// and deep-link to the correct settings panes.
final class PermissionsManager {

    /// Whether the process is trusted for the Accessibility API.
    var hasAccessibility: Bool {
        AXIsProcessTrusted()
    }

    /// Whether the process may listen to HID (keyboard) events.
    var hasInputMonitoring: Bool {
        IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    }

    var allGranted: Bool {
        hasAccessibility && hasInputMonitoring
    }

    /// Show the system Accessibility prompt (no-op if already trusted).
    func requestAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    /// Show the system Input Monitoring prompt (no-op if already granted).
    @discardableResult
    func requestInputMonitoring() -> Bool {
        IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
    }

    func openAccessibilitySettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    func openInputMonitoringSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")
    }

    private func open(_ string: String) {
        guard let url = URL(string: string) else { return }
        NSWorkspace.shared.open(url)
    }
}
