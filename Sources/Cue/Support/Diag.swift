import Foundation

/// Writes small diagnostic status files under
/// ~/Library/Application Support/Cue/ off the main thread, so troubleshooting
/// output never stalls the event tap / AX path.
enum Diag {
    private static let queue = DispatchQueue(label: "io.infinitygames.cue.diag", qos: .utility)

    static func write(_ file: String, _ line: String) {
        queue.async {
            let dir = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/Cue", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? (line + "\n").write(to: dir.appendingPathComponent(file), atomically: true, encoding: .utf8)
        }
    }
}
