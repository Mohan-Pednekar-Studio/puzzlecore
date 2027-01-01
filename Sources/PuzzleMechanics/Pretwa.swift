import Foundation

/// Neutral solo tactic on the Pretwa board: three concentric circles crossed by
/// three diameters, 19 points, nine stones a side. Point 0 is the centre; point
/// 1 + (ring − 1) × 6 + spoke lies on ring 1...3 (inner to outer), spoke 0...5.
/// This is not a full match: from a position reached by legal play, win in the
/// turns allowed against every reply.
package enum Pretwa {
    static let nodeCount = 19
    static func point(ring: Int, spoke: Int) -> Int { 1 + (ring - 1) * 6 + spoke }

    static let lines: [LeapCapture.Line] =
        (1...3).map { (ring: Int) -> LeapCapture.Line in
            .init(points: (0..<6).map { point(ring: ring, spoke: $0) }, circular: true)
        } + (0..<3).map { (spoke: Int) -> LeapCapture.Line in
            let near: [Int] = [3, 2, 1].map { point(ring: $0, spoke: spoke) }
            let far: [Int] = [1, 2, 3].map { point(ring: $0, spoke: spoke + 3) }
            return .init(points: near + [0] + far, circular: false)
        }

    static let rules = LeapCapture(nodeCount: nodeCount, losingCount: 3, lines: lines)

    /// Nine stones each on three consecutive radii, the centre empty.
    static let initial: LeapCapture.Board = {
        func stones(_ spokes: Range<Int>) -> UInt64 {
            var bits: UInt64 = 0
            for ring in 1...3 {
                for spoke in spokes { bits |= 1 << UInt64(point(ring: ring, spoke: spoke)) }
            }
            return bits
        }
        return .init(mover: stones(0..<3), other: stones(3..<6))
    }()

    static func turns(for difficulty: Difficulty) -> Int? {
        switch difficulty {
        case .beginner: 1
        case .easy: 2
        case .medium: 3
        default: nil
        }
    }

    struct Candidate {
        let board: LeapCapture.Board
        /// The turns played from `initial`, alternating sides.
        let history: [LeapCapture.Turn]
    }

    static func generate(seed: UInt64, band: Difficulty) -> Candidate? {
        guard let depth = turns(for: band) else { return nil }
        var rng = SeededRandom(seed: seed)
        for _ in 0..<400 {
            var board = initial, history = [LeapCapture.Turn]()
            for _ in 0..<80 {
                let mine = board.mover.nonzeroBitCount, theirs = board.other.nonzeroBitCount
                guard mine > rules.losingCount, theirs > rules.losingCount else { break }
                // Half the qualifying positions are passed over, so that
                // different seeds rarely land on the same board.
                if mine >= 4, theirs <= 7, rules.winningDepth(board, limit: depth) == depth,
                   rng.int(below: 2) == 0 {
                    return .init(board: board, history: history)
                }
                var choices = rules.turns(board)
                guard !choices.isEmpty else { break }
                // Mostly avoid leaving a stone to be taken, so games last long
                // enough to reach varied positions.
                if rng.int(below: 100) >= 35 {
                    let safe = choices.filter { turn in
                        rules.openings(turn.board.swapped).allSatisfy { $0.over == nil }
                    }
                    if !safe.isEmpty { choices = safe }
                }
                let turn = choices[rng.int(below: choices.count)]
                history.append(turn)
                board = turn.board.swapped
            }
        }
        return nil
    }
}

/// Local solo practice, separate from the calibrated daily catalogue and any
/// competition wire. Positions are stable across replay.
public struct PretwaPuzzle: Equatable, Sendable {
    public let seed: UInt64
    public let recipeVersion: Int
    public let difficulty: Difficulty
    fileprivate let root: LeapCapture.Board
    public var player: [Int] { LeapCapture.points(root.mover) }
    public var defender: [Int] { LeapCapture.points(root.other) }
}

public struct PretwaHop: Equatable, Sendable {
    public let from: Int
    public let to: Int
    public let captured: Int?
    fileprivate init(_ hop: LeapCapture.Hop) {
        from = hop.from; to = hop.to; captured = hop.over
    }
}

public enum PretwaGenerator {
    public static let recipeVersion = 1
    public static let supportedDifficulties: [Difficulty] = [.beginner, .easy, .medium]
    public static let nodeCount = Pretwa.nodeCount
    /// Adjacent point pairs, each once.
    public static var links: [[Int]] {
        Pretwa.rules.adjacent.enumerated().flatMap { from, near in
            near.filter { $0 > from }.map { [from, $0] }
        }
    }
    public static func generate(difficulty: Difficulty, seed: UInt64) -> PretwaPuzzle? {
        guard let candidate = Pretwa.generate(seed: seed, band: difficulty) else { return nil }
        return .init(seed: seed, recipeVersion: recipeVersion, difficulty: difficulty, root: candidate.board)
    }
    public static func replay(recipeVersion: Int, difficulty: Difficulty, seed: UInt64) -> PretwaPuzzle? {
        guard recipeVersion == Self.recipeVersion else { return nil }
        return generate(difficulty: difficulty, seed: seed)
    }
}

public struct PretwaSession: Sendable {
    public enum Status: String, Sendable { case playing, won, failed }
    public struct Transition: Equatable, Sendable {
        public let hop: PretwaHop
        /// The opponent's whole turn, empty while the player's turn continues.
        public let reply: [PretwaHop]
        public let status: Status
    }
    public let puzzle: PretwaPuzzle
    private var board: LeapCapture.Board
    public private(set) var status: Status = .playing
    /// Player turns left, including one in progress.
    public private(set) var remaining: Int
    /// The stone that must keep capturing, if the turn is part way through.
    public private(set) var active: Int?
    public var player: [Int] { LeapCapture.points(board.mover) }
    public var defender: [Int] { LeapCapture.points(board.other) }

    public init(puzzle: PretwaPuzzle) {
        self.puzzle = puzzle
        board = puzzle.root
        remaining = Pretwa.turns(for: puzzle.difficulty) ?? 1
    }

    private var legalHops: [LeapCapture.Hop] {
        guard status == .playing else { return [] }
        if let active { return Pretwa.rules.captures(board, from: active) }
        return Pretwa.rules.openings(board)
    }
    public var legal: [PretwaHop] { legalHops.map(PretwaHop.init) }

    public mutating func play(from: Int, to: Int) -> Transition? {
        guard let hop = legalHops.first(where: { $0.from == from && $0.to == to }) else { return nil }
        let rules = Pretwa.rules
        board = rules.apply(board, hop)
        if hop.over != nil, !rules.captures(board, from: to).isEmpty {
            active = to
            return .init(hop: PretwaHop(hop), reply: [], status: status)
        }
        active = nil
        remaining -= 1
        if rules.won(board) {
            status = .won
        } else if remaining == 0 {
            status = .failed
        }
        guard status == .playing else { return .init(hop: PretwaHop(hop), reply: [], status: status) }
        // `won` above rules out an opponent with no turn.
        let reply = defence(rules.turns(board.swapped))
        board = reply.board.swapped
        if rules.won(reply.board) { status = .failed }
        return .init(hop: PretwaHop(hop), reply: reply.hops.map(PretwaHop.init), status: status)
    }

    /// The opponent wins at once if it can. Otherwise it takes a turn after which
    /// no win can be forced in the turns left, so a wrong choice cannot be
    /// rescued; among those (or all, if none) it leaves the fewest immediate
    /// wins. Enumeration order settles ties.
    private func defence(_ replies: [LeapCapture.Turn]) -> LeapCapture.Turn {
        let rules = Pretwa.rules
        if let winning = replies.first(where: { rules.won($0.board) }) { return winning }
        let refuting = replies.filter { reply in
            var budget = 200_000
            return rules.canForce(reply.board.swapped, turns: remaining, budget: &budget) == false
        }
        let pool = refuting.isEmpty ? replies : refuting
        func threats(_ reply: LeapCapture.Turn) -> Int {
            rules.turns(reply.board.swapped).filter { rules.won($0.board) }.count
        }
        return pool.min { threats($0) < threats($1) }!
    }
}
