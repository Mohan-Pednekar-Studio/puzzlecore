import Foundation

/// Neutral solo tactic with the Vai Lung Thlan rules: two rows of six pits, five
/// seeds each. A handful is sown one by one round the board in one lap. If the
/// last seed lands in an empty pit it is taken, with every pit behind it that
/// also holds exactly one, as long as the run is unbroken. The player must take
/// the target number of seeds in the turns allowed, against every reply.
package enum SeedCapture {
    static let pitCount = 12
    static let initial = [Int](repeating: 5, count: pitCount)
    /// Pits 0...5 are the player's; sowing runs towards higher numbers.
    static func row(_ side: Int) -> Range<Int> { (side * 6)..<(side * 6 + 6) }
    static func moves(_ seeds: [Int], side: Int) -> [Int] { row(side).filter { seeds[$0] > 0 } }

    static func apply(_ seeds: [Int], pit: Int) -> (seeds: [Int], taken: Int) {
        var next = seeds, at = pit
        let hand = next[pit]
        next[pit] = 0
        for _ in 0..<hand {
            at = (at + 1) % pitCount
            next[at] += 1
        }
        var taken = 0
        while hand > 0, taken < pitCount, next[at] == 1 {
            next[at] = 0
            taken += 1
            at = (at + pitCount - 1) % pitCount
        }
        return (next, taken)
    }

    /// Whether playing `pit` takes `need` seeds within `turns` own turns.
    static func forces(_ seeds: [Int], pit: Int, turns: Int, need: Int) -> Bool {
        let first = apply(seeds, pit: pit)
        if first.taken >= need { return true }
        guard turns > 1 else { return false }
        let replies = moves(first.seeds, side: 1)
        let after = replies.isEmpty ? [first.seeds] : replies.map { apply(first.seeds, pit: $0).seeds }
        return after.allSatisfy { canForce($0, turns: turns - 1, need: need - first.taken) }
    }
    static func canForce(_ seeds: [Int], turns: Int, need: Int) -> Bool {
        moves(seeds, side: 0).contains { forces(seeds, pit: $0, turns: turns, need: need) }
    }

    /// The most seeds that can be forced, if exactly one of at least three pits
    /// does it in `turns` turns and none does it sooner.
    static func target(_ seeds: [Int], turns: Int) -> Int? {
        let choices = moves(seeds, side: 0)
        guard choices.count > 2 else { return nil }
        var most = 0
        while most < 60, canForce(seeds, turns: turns, need: most + 1) { most += 1 }
        guard most >= 3,
              choices.filter({ forces(seeds, pit: $0, turns: turns, need: most) }).count == 1,
              turns == 1 || !canForce(seeds, turns: turns - 1, need: most)
        else { return nil }
        return most
    }

    static func turns(for difficulty: Difficulty) -> Int? {
        switch difficulty {
        case .beginner: 1
        case .easy: 2
        case .medium: 3
        default: nil
        }
    }

    struct Candidate {
        let seeds: [Int]
        let target: Int
        /// Pits played from `initial`; the side follows from the board.
        let history: [(side: Int, pit: Int)]
    }

    static func generate(seed: UInt64, band: Difficulty) -> Candidate? {
        guard let depth = turns(for: band) else { return nil }
        var rng = SeededRandom(seed: seed)
        for _ in 0..<400 {
            var seeds = initial, side = 0, history = [(side: Int, pit: Int)]()
            for ply in 0..<120 {
                let left = seeds.reduce(0, +)
                if left < 12 { break }
                if side == 0, ply >= 8, left <= 36, let target = target(seeds, turns: depth), rng.int(below: 2) == 0 {
                    return .init(seeds: seeds, target: target, history: history)
                }
                let choices = moves(seeds, side: side)
                if !choices.isEmpty {
                    let pit = choices[rng.int(below: choices.count)]
                    seeds = apply(seeds, pit: pit).seeds
                    history.append((side, pit))
                }
                side = 1 - side
            }
        }
        return nil
    }
}

public struct SeedCapturePuzzle: Equatable, Sendable {
    public let seed: UInt64
    public let recipeVersion: Int
    public let difficulty: Difficulty
    public let seeds: [Int]
    public let target: Int
}

public enum SeedCaptureGenerator {
    public static let recipeVersion = 1
    public static let supportedDifficulties: [Difficulty] = [.beginner, .easy, .medium]
    public static func generate(difficulty: Difficulty, seed: UInt64) -> SeedCapturePuzzle? {
        guard let candidate = SeedCapture.generate(seed: seed, band: difficulty) else { return nil }
        return .init(seed: seed, recipeVersion: recipeVersion, difficulty: difficulty,
                     seeds: candidate.seeds, target: candidate.target)
    }
    public static func replay(recipeVersion: Int, difficulty: Difficulty, seed: UInt64) -> SeedCapturePuzzle? {
        guard recipeVersion == Self.recipeVersion else { return nil }
        return generate(difficulty: difficulty, seed: seed)
    }
}

public struct SeedCaptureSession: Sendable {
    public enum Status: String, Sendable { case playing, won, failed }
    public struct Transition: Equatable, Sendable {
        public let pit: Int
        public let taken: Int
        public let reply: Int?
        public let status: Status
    }
    public let puzzle: SeedCapturePuzzle
    public private(set) var seeds: [Int]
    public private(set) var status: Status = .playing
    public private(set) var remaining: Int
    /// Seeds the player has taken so far.
    public private(set) var taken = 0

    public init(puzzle: SeedCapturePuzzle) {
        self.puzzle = puzzle
        seeds = puzzle.seeds
        remaining = SeedCapture.turns(for: puzzle.difficulty) ?? 1
    }

    /// The player's pits, 0...5; the opponent's are 6...11.
    public var legal: [Int] { status == .playing ? SeedCapture.moves(seeds, side: 0) : [] }

    /// A pit that still reaches the target in time, or nil if none does.
    public var hint: Int? {
        legal.first { SeedCapture.forces(seeds, pit: $0, turns: remaining, need: puzzle.target - taken) }
    }

    public mutating func play(pit: Int) -> Transition? {
        guard legal.contains(pit) else { return nil }
        let result = SeedCapture.apply(seeds, pit: pit)
        seeds = result.seeds
        taken += result.taken
        remaining -= 1
        var reply: Int?
        if taken >= puzzle.target {
            status = .won
        } else if remaining == 0 {
            status = .failed
        } else {
            reply = defence()
            if let reply { seeds = SeedCapture.apply(seeds, pit: reply).seeds }
            if SeedCapture.moves(seeds, side: 0).isEmpty { status = .failed }
        }
        return .init(pit: pit, taken: result.taken, reply: reply, status: status)
    }

    /// The opponent takes a reply after which the target cannot be forced, and
    /// otherwise its lowest legal pit.
    private func defence() -> Int? {
        let replies = SeedCapture.moves(seeds, side: 1)
        return replies.first {
            !SeedCapture.canForce(SeedCapture.apply(seeds, pit: $0).seeds,
                                  turns: remaining, need: puzzle.target - taken)
        } ?? replies.first
    }
}
