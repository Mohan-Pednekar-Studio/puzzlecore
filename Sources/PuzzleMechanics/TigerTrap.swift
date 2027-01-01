import Foundation

/// Neutral solo tactic on the Bagh Bandi board: two tigers against twenty goats,
/// which start in four piles of five. A goat, or a pile's top goat, steps to an
/// empty point; a tiger steps or leaps a goat or pile, taking one goat. The
/// player moves the goats and must leave both tigers without a move in the turns
/// allowed, against every reply. One leap a turn; leaping is optional.
package enum TigerTrap {
    static let pointCount = 25
    struct Move: Hashable, Sendable {
        let from: Int
        let to: Int
        let over: Int?
    }
    struct Position: Hashable, Sendable {
        /// Two points, ascending.
        var tigers: [Int]
        /// Goats on each point; only an unmoved pile holds more than one.
        var goats: [Int]
    }

    static let adjacent: [[Int]] = {
        var near = [Set<Int>](repeating: [], count: pointCount)
        for line in Alquerque.lines {
            for (a, b) in zip(line, line.dropFirst()) { near[a].insert(b); near[b].insert(a) }
        }
        return near.map { $0.sorted() }
    }()
    private static let leaps: [[(over: Int, to: Int)]] = {
        var result = [[(over: Int, to: Int)]](repeating: [], count: pointCount)
        for line in Alquerque.lines where line.count >= 3 {
            for i in 0..<(line.count - 2) {
                result[line[i]].append((line[i + 1], line[i + 2]))
                result[line[i + 2]].append((line[i + 1], line[i]))
            }
        }
        return result
    }()

    static let initial: Position = {
        var goats = [Int](repeating: 0, count: pointCount)
        for point in [1, 3, 11, 13] { goats[point] = 5 }
        return .init(tigers: [7, 17], goats: goats)
    }()

    static func open(_ p: Position, _ point: Int) -> Bool { p.goats[point] == 0 && !p.tigers.contains(point) }

    static func goatMoves(_ p: Position) -> [Move] {
        var result = [Move]()
        for from in 0..<pointCount where p.goats[from] > 0 {
            for to in adjacent[from] where open(p, to) { result.append(.init(from: from, to: to, over: nil)) }
        }
        return result
    }
    static func tigerMoves(_ p: Position) -> [Move] {
        var result = [Move]()
        for from in p.tigers {
            for to in adjacent[from] where open(p, to) { result.append(.init(from: from, to: to, over: nil)) }
            for leap in leaps[from] where p.goats[leap.over] > 0 && open(p, leap.to) {
                result.append(.init(from: from, to: leap.to, over: leap.over))
            }
        }
        return result
    }
    static func applyGoat(_ p: Position, _ move: Move) -> Position {
        var next = p
        next.goats[move.from] -= 1
        next.goats[move.to] += 1
        return next
    }
    static func applyTiger(_ p: Position, _ move: Move) -> Position {
        var next = p
        if let over = move.over { next.goats[over] -= 1 }
        next.tigers = next.tigers.map { $0 == move.from ? move.to : $0 }.sorted()
        return next
    }
    static func trapped(_ p: Position) -> Bool { tigerMoves(p).isEmpty }

    /// `after` is what a goat move left. Nil when the budget runs out.
    static func forces(_ after: Position, turns: Int, budget: inout Int) -> Bool? {
        guard budget > 0 else { return nil }
        budget -= 1
        let replies = tigerMoves(after)
        if replies.isEmpty { return true }
        guard turns > 1 else { return false }
        for reply in replies {
            guard let found = canForce(applyTiger(after, reply), turns: turns - 1, budget: &budget) else { return nil }
            if !found { return false }
        }
        return true
    }
    static func canForce(_ p: Position, turns: Int, budget: inout Int) -> Bool? {
        for move in goatMoves(p) {
            guard let found = forces(applyGoat(p, move), turns: turns, budget: &budget) else { return nil }
            if found { return true }
        }
        return false
    }
    static func winningDepth(_ p: Position, limit: Int) -> Int? {
        let choices = goatMoves(p)
        guard choices.count > 2 else { return nil }
        var budget = 40_000
        for depth in 1...max(1, limit) {
            var found = 0
            for move in choices {
                guard let forced = forces(applyGoat(p, move), turns: depth, budget: &budget) else { return nil }
                if forced { found += 1 }
            }
            if found > 0 { return found == 1 ? depth : nil }
        }
        return nil
    }

    static func turns(for difficulty: Difficulty) -> Int? {
        switch difficulty {
        case .beginner: 1
        case .easy: 2
        default: nil
        }
    }

    struct Candidate {
        let position: Position
        /// Moves from `initial`, goats first, then alternating.
        let history: [Move]
    }

    static func generate(seed: UInt64, band: Difficulty) -> Candidate? {
        guard let depth = turns(for: band) else { return nil }
        var rng = SeededRandom(seed: seed)
        for _ in 0..<400 {
            var p = initial, history = [Move]()
            for _ in 0..<150 {
                var moves = goatMoves(p)
                if moves.isEmpty { break }
                // Half the qualifying positions are passed over for variety.
                if tigerMoves(p).count <= 3 + depth, winningDepth(p, limit: depth) == depth, rng.int(below: 2) == 0 {
                    return .init(position: p, history: history)
                }
                // The goats mostly hem the tigers in without offering a goat.
                if rng.int(below: 100) < 92 {
                    let scored = moves.map { (move: Move) -> (move: Move, takes: Int, room: Int) in
                        let replies = tigerMoves(applyGoat(p, move))
                        return (move, replies.filter { $0.over != nil }.count, replies.count)
                    }
                    let takes = scored.map(\.takes).min()!
                    let safe = scored.filter { $0.takes == takes }
                    let room = safe.map(\.room).min()!
                    moves = rng.int(below: 100) < 70 ? safe.filter { $0.room == room }.map(\.move) : safe.map(\.move)
                }
                let move = moves[rng.int(below: moves.count)]
                p = applyGoat(p, move)
                history.append(move)
                let replies = tigerMoves(p)
                if replies.isEmpty { break }
                let taking = replies.filter { $0.over != nil }
                let reply = !taking.isEmpty && rng.int(below: 100) < 35
                    ? taking[rng.int(below: taking.count)] : replies[rng.int(below: replies.count)]
                p = applyTiger(p, reply)
                history.append(reply)
            }
        }
        return nil
    }
}

public struct TigerTrapPuzzle: Equatable, Sendable {
    public let seed: UInt64
    public let recipeVersion: Int
    public let difficulty: Difficulty
    fileprivate let root: TigerTrap.Position
    public var tigers: [Int] { root.tigers }
    public var goats: [Int] { root.goats }
}

public struct TigerTrapMove: Equatable, Sendable {
    public let from: Int
    public let to: Int
    public let captured: Int?
    fileprivate init(_ move: TigerTrap.Move) { from = move.from; to = move.to; captured = move.over }
}

public enum TigerTrapGenerator {
    public static let recipeVersion = 1
    public static let supportedDifficulties: [Difficulty] = [.beginner, .easy]
    public static var points: [LeapPoint] { Alquerque.points }
    public static var segments: [[Int]] { Alquerque.segments }
    public static func generate(difficulty: Difficulty, seed: UInt64) -> TigerTrapPuzzle? {
        guard let candidate = TigerTrap.generate(seed: seed, band: difficulty) else { return nil }
        return .init(seed: seed, recipeVersion: recipeVersion, difficulty: difficulty, root: candidate.position)
    }
    public static func replay(recipeVersion: Int, difficulty: Difficulty, seed: UInt64) -> TigerTrapPuzzle? {
        guard recipeVersion == Self.recipeVersion else { return nil }
        return generate(difficulty: difficulty, seed: seed)
    }
}

public struct TigerTrapSession: Sendable {
    public enum Status: String, Sendable { case playing, won, failed }
    public struct Transition: Equatable, Sendable {
        public let move: TigerTrapMove
        public let reply: TigerTrapMove?
        public let status: Status
    }
    private static let budget = 400_000
    public let puzzle: TigerTrapPuzzle
    private var position: TigerTrap.Position
    public private(set) var status: Status = .playing
    public private(set) var remaining: Int
    public var tigers: [Int] { position.tigers }
    public var goats: [Int] { position.goats }

    public init(puzzle: TigerTrapPuzzle) {
        self.puzzle = puzzle
        position = puzzle.root
        remaining = TigerTrap.turns(for: puzzle.difficulty) ?? 1
    }

    public var legal: [TigerTrapMove] {
        status == .playing ? TigerTrap.goatMoves(position).map(TigerTrapMove.init) : []
    }

    /// A move that still traps both tigers in time, or nil if none does.
    public var hint: TigerTrapMove? {
        guard status == .playing else { return nil }
        var budget = Self.budget
        for move in TigerTrap.goatMoves(position)
        where TigerTrap.forces(TigerTrap.applyGoat(position, move), turns: remaining, budget: &budget) == true {
            return TigerTrapMove(move)
        }
        return nil
    }

    public mutating func play(from: Int, to: Int) -> Transition? {
        guard status == .playing,
              let move = TigerTrap.goatMoves(position).first(where: { $0.from == from && $0.to == to })
        else { return nil }
        position = TigerTrap.applyGoat(position, move)
        remaining -= 1
        var reply: TigerTrap.Move?
        if TigerTrap.trapped(position) {
            status = .won
        } else if remaining == 0 {
            status = .failed
        } else {
            let chosen = defence(TigerTrap.tigerMoves(position))
            position = TigerTrap.applyTiger(position, chosen)
            reply = chosen
            if TigerTrap.goatMoves(position).isEmpty { status = .failed }
        }
        return .init(move: TigerTrapMove(move), reply: reply.map(TigerTrapMove.init), status: status)
    }

    /// The tigers take a reply after which they cannot be trapped in the turns
    /// left, preferring one that takes a goat.
    private func defence(_ replies: [TigerTrap.Move]) -> TigerTrap.Move {
        let refuting = replies.filter { reply in
            var budget = Self.budget
            return TigerTrap.canForce(TigerTrap.applyTiger(position, reply), turns: remaining, budget: &budget) == false
        }
        let pool = refuting.isEmpty ? replies : refuting
        return pool.first { $0.over != nil } ?? pool[0]
    }
}
