import PuzzleMechanics
import Foundation

/// Shadow-only exact matching for a future versioned shared difficulty
/// catalogue. No capability table is installed here: every input must come
/// from reviewed absolute-band evidence, not nominal family labels.
/// Keeping the matcher separate lets us prove assignment feasibility before
/// any live daily/league/journey selector changes.
enum CalibrationSlateMatcher {
    static func distinctFamilies(
        for requested: [Difficulty],
        in pool: [PuzzleKind],
        supported: [PuzzleKind: Set<Difficulty>],
        seed: UInt64
    ) -> [PuzzleKind]? {
        guard Set(pool).count == pool.count, requested.count <= pool.count else { return nil }
        var rng = SeededRandom(seed: seed)
        let shuffled = rng.shuffled(pool)
        let options = requested.map { tier in shuffled.filter { supported[$0]?.contains(tier) == true } }
        if options.contains(where: { $0.isEmpty }) { return nil }
        // Work on the most constrained slots first. Augmenting-path
        // bipartite matching is polynomial; a greedy choice may falsely reject
        // a feasible slate.
        // Report final assignments in the original release/slot order.
        let order = requested.indices.sorted {
            options[$0].count == options[$1].count ? $0 < $1 : options[$0].count < options[$1].count
        }
        var assignment = [PuzzleKind?](repeating: nil, count: requested.count)
        var owner = [PuzzleKind: Int]()
        func augment(_ slot: Int, seen: inout Set<PuzzleKind>) -> Bool {
            for family in options[slot] where seen.insert(family).inserted {
                if let previous = owner[family], !augment(previous, seen: &seen) { continue }
                owner[family] = slot; assignment[slot] = family
                return true
            }
            return false
        }
        for slot in order {
            var seen = Set<PuzzleKind>()
            guard augment(slot, seen: &seen) else { return nil }
        }
        return assignment.compactMap { $0 }
    }
}
