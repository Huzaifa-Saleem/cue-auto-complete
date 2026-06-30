import Foundation
import os

/// Lightweight logging. Routes to the unified logging system (visible in
/// Console.app / `log stream`) and, when `CUE_DEBUG` is set in the environment,
/// also echoes to stderr so you can watch capture activity while running the
/// binary from a terminal.
enum Log {
    static let general = Logger(subsystem: AppInfo.bundleIdentifier, category: "general")
    static let capture = Logger(subsystem: AppInfo.bundleIdentifier, category: "capture")
    static let engine = Logger(subsystem: AppInfo.bundleIdentifier, category: "engine")

    private static let debugEnabled = ProcessInfo.processInfo.environment["CUE_DEBUG"] != nil

    static func debug(_ category: String, _ message: @autoclosure () -> String) {
        guard debugEnabled else { return }
        FileHandle.standardError.write(Data("[\(category)] \(message())\n".utf8))
    }
}
