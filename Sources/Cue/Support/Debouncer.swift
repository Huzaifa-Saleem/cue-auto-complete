import Foundation

/// Coalesces rapid calls: only the last `call` within `interval` runs.
/// Used to wait for a pause in typing before doing expensive work
/// (reading the focused element, requesting a completion).
final class Debouncer {
    /// Mutable so callers can retune the debounce window at runtime.
    var interval: TimeInterval
    private let queue: DispatchQueue
    private var workItem: DispatchWorkItem?

    init(interval: TimeInterval, queue: DispatchQueue = .main) {
        self.interval = interval
        self.queue = queue
    }

    func call(_ action: @escaping () -> Void) {
        workItem?.cancel()
        let item = DispatchWorkItem(block: action)
        workItem = item
        queue.asyncAfter(deadline: .now() + interval, execute: item)
    }

    func cancel() {
        workItem?.cancel()
        workItem = nil
    }
}
