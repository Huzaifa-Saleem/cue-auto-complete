import CoreGraphics

/// Synthesizes keyboard shortcuts (Cmd-C / Cmd-V) for the copy/paste-based
/// selection capture and replacement. Events are tagged with the injection
/// sentinel so Cue's own event tap ignores them.
enum Keystrokes {
    /// Press ⌘+<key> (down then up), e.g. ⌘C or ⌘V.
    static func commandKey(_ key: CGKeyCode) {
        let source = CGEventSource(stateID: .privateState)
        post(source, key, down: true)
        post(source, key, down: false)
    }

    private static func post(_ source: CGEventSource?, _ key: CGKeyCode, down: Bool) {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down) else { return }
        event.flags = .maskCommand
        event.setIntegerValueField(.eventSourceUserData, value: InjectionMarker.sentinel)
        event.post(tap: .cghidEventTap)
    }
}
