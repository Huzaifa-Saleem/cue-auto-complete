import AppKit

// Cue runs as a menu-bar "accessory" app: no Dock icon, no main window.
// All UI lives in the status bar and in transient overlay/settings panels.
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
