import Foundation

/// A short rolling memory of what the user has recently been writing, so the
/// model can suggest coherent next steps ("previous thing we did on that
/// screen"), not just continue the current fragment.
///
/// It coalesces the stream of "text before caret" snapshots into distinct
/// completed entries: while the text keeps extending the same line/thought it's
/// treated as one in-progress entry; when it diverges (a new line, a cleared
/// field, or an app switch) the previous thought is committed to history.
final class SessionHistory {

    private var completed: [String] = []
    private var current = ""
    private var currentApp: String?

    private let maxEntries = 8
    private let maxLen = 240

    /// Feed the latest text-before-caret for the focused app.
    func update(app: String?, textBeforeCaret: String) {
        let text = normalize(textBeforeCaret)
        if app != currentApp {
            flush()
            currentApp = app
        }
        if current.isEmpty || text.hasPrefix(current) || current.hasPrefix(text) {
            current = text                 // still the same thought, extended
        } else {
            flush()                        // diverged → commit the old thought
            current = text
        }
    }

    /// Commit the in-progress thought to history (call on Return / field reset).
    func flush() {
        let value = normalize(current)
        current = ""
        guard value.count >= 4, completed.last != value else { return }
        completed.append(String(value.suffix(maxLen)))
        if completed.count > maxEntries { completed.removeFirst() }
    }

    /// The most recent distinct thoughts (oldest first).
    func recent(limit: Int = 5) -> [String] {
        Array(completed.suffix(limit))
    }

    func reset() {
        completed.removeAll()
        current = ""
        currentApp = nil
    }

    private func normalize(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
