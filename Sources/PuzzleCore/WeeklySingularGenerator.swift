import PuzzleMechanics
import Foundation

/// Singular is not a member of Difficulty.allCases. These independently
/// generated move problems require 2–3× the exact shortest moves and V3's
/// deterministic reference work of a seeded Cosmic comparison of the family.
/// It is a bounded proof of logical work, not an empirical human timing claim.
public enum WeeklySingularGenerator {
    public struct Generated: Sendable {
        public let puzzle: Puzzle
        public let reference: LeagueScoring.Reference
        public let cosmicReference: LeagueScoring.Reference
    }
    /// Keep comparator generation bounded and keep the first valid Cosmic
    /// comparator. Only extend the search for a calibrated harder candidate.
    static let comparisonSearchLimit = 32
    static let candidateSearchLimit = 128

    static func family(week: LeagueWeek, league: League) -> PuzzleKind {
        let key = Seeds.combine(0x5349_4E47_554C_0004, UInt64(bitPattern: Int64(week.monday.dayNumber)), UInt64(league.rawValue))
        return key.isMultiple(of: 2) ? .waterJugs : .towerOfHanoi
    }
    static func generate(family: PuzzleKind, seed: UInt64) -> Generated? {
        guard family == .towerOfHanoi || family == .waterJugs else { return nil }
        // Produce a genuine ordinary Cosmic comparison within its existing
        // shape/depth band, but with a hard attempt bound even here.
        let comparisonSeed = Seeds.combine(seed, 0x434F_534D_4943)
        var comparisonRNG = SeededRandom(seed: comparisonSeed)
        var comparison: Puzzle?
        for _ in 0..<comparisonSearchLimit {
            if family == .towerOfHanoi {
                comparison = hanoiBoard(seed: comparisonSeed, discs: 7, range: 64...127, rng: &comparisonRNG)
            } else {
                comparison = jugsBoard(seed: comparisonSeed, largest: 12...16, range: 7...100, farthest: true, rng: &comparisonRNG)
            }
            if let comparison, PuzzleValidator.validate(comparison).isValid { break }
            comparison = nil
        }
        guard let comparison else { return nil }
        let cosmic = LeagueScoring.reference(for: comparison)
        guard let cosmicMoves = cosmic.moves, cosmicMoves > 0 else { return nil }
        let band = (cosmicMoves * 2)...(cosmicMoves * 3)
        var rng = SeededRandom(seed: seed)
        for _ in 0..<candidateSearchLimit {
            let candidate: Puzzle?
            if family == .towerOfHanoi { candidate = hanoi(seed: seed, range: band, rng: &rng) }
            else { candidate = jugs(seed: seed, range: band, rng: &rng) }
            guard let candidate, PuzzleValidator.validate(candidate).isValid else { continue }
            let reference = LeagueScoring.reference(for: candidate)
            guard let moves = reference.moves, band.contains(moves),
                  (2 * cosmic.milliseconds...3 * cosmic.milliseconds).contains(reference.milliseconds) else { continue }
            return .init(puzzle: candidate, reference: reference, cosmicReference: cosmic)
        }
        // Never fall back to an easier ordinary Cosmic board.
        return nil
    }

    private static func hanoi(seed: UInt64, range: ClosedRange<Int>, rng: inout SeededRandom) -> Puzzle? {
        let discs = 8 + rng.int(below: 2)
        return hanoiBoard(seed: seed, discs: discs, range: range, rng: &rng)
    }

    private static func hanoiBoard(seed: UInt64, discs n: Int, range: ClosedRange<Int>, rng: inout SeededRandom) -> Puzzle? {
        let target = rng.int(below: 3), start = (0..<n).map { _ in rng.int(below: 3) }
        guard let path = TowerOfHanoi.fewestMoves(start, target: target, budget: range.upperBound), range.contains(path.count) else { return nil }
        var layout = Array(repeating: -1, count: n * n)
        var givens = [Int?](repeating: 0, count: n * n), solution = Array(repeating: 0, count: n * n)
        for i in 0..<n { layout[i] = start[i]; givens[i] = nil; solution[i] = target }
        layout[n] = path.count; layout[n + 1] = target
        return Puzzle(kind: .towerOfHanoi, difficulty: .expert, seed: seed, size: n, givens: givens, solution: solution, layout: layout)
    }

    private static func jugs(seed: UInt64, range: ClosedRange<Int>, rng: inout SeededRandom) -> Puzzle? {
        jugsBoard(seed: seed, largest: 22...49, range: range, farthest: false, rng: &rng)
    }

    private static func jugsBoard(seed: UInt64, largest: ClosedRange<Int>, range: ClosedRange<Int>, farthest: Bool, rng: inout SeededRandom) -> Puzzle? {
        let big = largest.lowerBound + rng.int(below: largest.count), middle = 3 + rng.int(below: big - 3), small = 1 + rng.int(below: middle - 1)
        let caps = [big, middle, small], start = [big, 0, 0]
        let choices = WaterJugs.distances(from: start, capacities: caps).filter { range.contains($0.value) }
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key.lexicographicallyPrecedes($1.key) }
        guard !choices.isEmpty else { return nil }
        let goal = choices[rng.int(below: farthest ? min(4, choices.count) : choices.count)]
        var layout = Array(repeating: -1, count: 9), givens = [Int?](repeating: 0, count: 9), solution = Array(repeating: 0, count: 9)
        for i in 0..<3 { layout[i] = caps[i]; layout[i + 3] = start[i]; givens[i] = nil; solution[i] = goal.key[i] }
        layout[6] = goal.value
        return Puzzle(kind: .waterJugs, difficulty: .expert, seed: seed, size: 3, givens: givens, solution: solution, layout: layout)
    }
}
