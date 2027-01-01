import Foundation

/// Internal bounded memoization of accepted, immutable puzzle recipes, never
/// player entries, results, or a caller's unaccepted generation root.
/// Concurrency: all cache state is protected by the lock. Generation remains
/// outside it; concurrent misses may recompute, with identical results.
#if os(WASI)
// The browser's existing portable engine does not require a thread-safe
// cache or a native lock. Keep the pure deterministic replay path there.
final class AcceptedNumericPuzzleMemo: Sendable {
    init(capacity: Int) {}
    func lookup(kind: PuzzleKind, band: Difficulty, seed: UInt64) -> Puzzle? { nil }
    func remember(_ puzzle: Puzzle) {}
}
#else
final class AcceptedNumericPuzzleMemo: @unchecked Sendable {
    private struct Key: Hashable {
        let kind: PuzzleKind
        let band: Difficulty
        let seed: UInt64
    }
    private let lock = NSLock()
    private let capacity: Int
    private var values: [Key: Puzzle] = [:]
    private var order: [Key] = []

    init(capacity: Int) { self.capacity = max(1, min(32, capacity)) }

    func lookup(kind: PuzzleKind, band: Difficulty, seed: UInt64) -> Puzzle? {
        let key = Key(kind: kind, band: band, seed: seed)
        lock.lock(); defer { lock.unlock() }
        guard let puzzle = values[key] else { return nil }
        touch(key)
        return puzzle
    }

    func remember(_ puzzle: Puzzle) {
        let key = Key(kind: puzzle.kind, band: puzzle.difficulty, seed: puzzle.seed)
        lock.lock(); defer { lock.unlock() }
        values[key] = puzzle
        touch(key)
        while order.count > capacity {
            values.removeValue(forKey: order.removeFirst())
        }
    }

    private func touch(_ key: Key) {
        order.removeAll { $0 == key }
        order.append(key)
    }
}

#endif
