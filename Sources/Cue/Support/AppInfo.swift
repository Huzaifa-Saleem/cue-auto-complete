import Foundation

/// Static metadata about the app, sourced from the bundle when available and
/// falling back to compile-time constants when run outside a bundle (e.g. via
/// `swift run` during development).
enum AppInfo {
    static let name = "Cue"
    static let tagline = "Your writing assistant, everywhere on your Mac."
    static let bundleIdentifier = "io.infinitygames.cue"

    static var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0"
    }

    static var build: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

    static var displayVersion: String {
        "\(version) (\(build))"
    }
}
