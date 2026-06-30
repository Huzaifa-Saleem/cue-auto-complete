import Foundation

/// A small, order-preserving least-recently-used cache. Not thread-safe — callers
/// must confine access to a single actor/queue (the engine uses it on the main
/// thread only).
final class LRUCache<Key: Hashable, Value> {
    private let capacity: Int
    private var storage: [Key: Value] = [:]
    private var usage: [Key] = []   // most-recently-used at the end

    init(capacity: Int) {
        self.capacity = max(1, capacity)
    }

    func value(forKey key: Key) -> Value? {
        guard let value = storage[key] else { return nil }
        touch(key)
        return value
    }

    func set(_ value: Value, forKey key: Key) {
        storage[key] = value
        touch(key)
        evictIfNeeded()
    }

    func removeAll() {
        storage.removeAll()
        usage.removeAll()
    }

    private func touch(_ key: Key) {
        if let index = usage.firstIndex(of: key) {
            usage.remove(at: index)
        }
        usage.append(key)
    }

    private func evictIfNeeded() {
        while usage.count > capacity {
            let oldest = usage.removeFirst()
            storage.removeValue(forKey: oldest)
        }
    }
}
