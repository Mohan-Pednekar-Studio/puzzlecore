import Foundation

/// Neutral solo tactics on traditional capture-by-leaping boards. Each is not a
/// full match: from a position reached by legal play, win in the turns allowed
/// against every reply.
///
/// - `pretwa`: three circles crossed by three diameters, 19 points, nine stones
///   a side. Captures are compulsory and continue.
/// - `dashGuti`: two triangles meeting at the centre plus a short cross line, 21
///   points, ten stones a side. Captures are compulsory and continue.
/// - `terhuchu`: the 5×5 alquerque board, ten stones a side starting on the two
///   nearest rows. A turn is one step or one leap; leaping is optional.
public enum LeapGame: String, CaseIterable, Codable, Sendable {
    case pretwa, dashGuti, terhuchu
}

/// A board point in a square running from −1 to 1, y downwards. The player's
/// side starts towards +x on the Pretwa board and towards +y on the others.
public struct LeapPoint: Equatable, Sendable {
    public let x: Double
    public let y: Double
}

private struct LeapBoardSpec: Sendable {
    let rules: LeapCapture
    let initial: LeapCapture.Board
    let points: [LeapPoint]
    /// End points of the straight lines to draw.
    let segments: [[Int]]
    /// Radii of the circular lines to draw.
    let rings: [Double]
    /// Generation takes positions with at least `minimumOwn` player stones and
    /// at most `maximumOpposing` opposing ones, within `plies` turns.
    let minimumOwn: Int
    let maximumOpposing: Int
    let plies: Int
}

private enum LeapBoards {
    static func bits(_ points: [Int]) -> UInt64 { points.reduce(0) { $0 | (1 << UInt64($1)) } }

    /// Point 0 is the centre; 1 + (ring − 1) × 6 + spoke lies on ring 1...3
    /// (inner to outer), spoke 0...5 clockwise from the top.
    static let pretwa: LeapBoardSpec = {
        func point(_ ring: Int, _ spoke: Int) -> Int { 1 + (ring - 1) * 6 + spoke }
        var lines = [LeapCapture.Line]()
        for ring in 1...3 {
            let around: [Int] = (0..<6).map { point(ring, $0) }
            lines.append(.init(points: around, circular: true))
        }
        for spoke in 0..<3 {
            let near: [Int] = [3, 2, 1].map { point($0, spoke) }
            let far: [Int] = [1, 2, 3].map { point($0, spoke + 3) }
            lines.append(.init(points: near + [0] + far, circular: false))
        }
        var points = [LeapPoint(x: 0, y: 0)]
        for ring in 1...3 {
            for spoke in 0..<6 {
                let angle = (Double(spoke) * 60 - 90) * Double.pi / 180
                let radius = Double(ring) / 3
                points.append(.init(x: radius * cos(angle), y: radius * sin(angle)))
            }
        }
        let near: [Int] = (1...3).flatMap { ring in (0..<3).map { point(ring, $0) } }
        let far: [Int] = (1...3).flatMap { ring in (3..<6).map { point(ring, $0) } }
        return LeapBoardSpec(
            rules: .init(nodeCount: 19, losingCount: 3, compulsory: true, chains: true, lines: lines),
            initial: .init(mover: bits(near), other: bits(far)),
            points: points,
            segments: (0..<3).map { [point(3, $0), point(3, $0 + 3)] },
            rings: [1.0 / 3, 2.0 / 3, 1],
            minimumOwn: 4, maximumOpposing: 7, plies: 80)
    }()

    /// Point 0 is the shared apex. The far triangle's rows are 1...9 and the
    /// near one's 10...18, each from its base; 19 and 20 end the cross line.
    static let dashGuti: LeapBoardSpec = {
        let far: [[Int]] = [[1, 2, 3], [4, 5, 6], [7, 8, 9]]
        let near: [[Int]] = [[10, 11, 12], [13, 14, 15], [16, 17, 18]]
        var lines = [LeapCapture.Line]()
        for column in 0..<3 {
            let down: [Int] = far.map { $0[column] }
            let beyond: [Int] = near.reversed().map { $0[2 - column] }
            lines.append(.init(points: down + [0] + beyond, circular: false))
        }
        for row in far + near + [[19, 0, 20]] { lines.append(.init(points: row, circular: false)) }
        var points = [LeapPoint(x: 0, y: 0)]
        for side in [-1.0, 1.0] {
            for row in 0..<3 {
                let depth = Double(3 - row) / 3
                for column in -1...1 { points.append(.init(x: Double(column) * 0.8 * depth, y: side * depth)) }
            }
        }
        points.append(.init(x: -0.55, y: 0))
        points.append(.init(x: 0.55, y: 0))
        let segments: [[Int]] = [[1, 12], [2, 11], [3, 10], [1, 3], [4, 6], [7, 9],
                                 [10, 12], [13, 15], [16, 18], [19, 20]]
        return LeapBoardSpec(
            rules: .init(nodeCount: 21, losingCount: 0, compulsory: true, chains: true, lines: lines),
            initial: .init(mover: bits(near.flatMap { $0 } + [20]), other: bits(far.flatMap { $0 } + [19])),
            points: points, segments: segments, rings: [],
            minimumOwn: 3, maximumOpposing: 3, plies: 200)
    }()

    /// Point y × 5 + x; the player starts on rows 3 and 4.
    static let terhuchu: LeapBoardSpec = {
        func point(_ x: Int, _ y: Int) -> Int { y * 5 + x }
        var ends = [[(Int, Int)]]()
        for i in 0..<5 {
            ends.append((0..<5).map { ($0, i) })
            ends.append((0..<5).map { (i, $0) })
        }
        for offset in [-2, 0, 2] {
            ends.append((0..<5).compactMap { (x: Int) -> (Int, Int)? in
                (0..<5).contains(x - offset) ? (x, x - offset) : nil
            })
        }
        for sum in [2, 4, 6] {
            ends.append((0..<5).compactMap { (x: Int) -> (Int, Int)? in
                (0..<5).contains(sum - x) ? (x, sum - x) : nil
            })
        }
        let lines: [LeapCapture.Line] = ends.map { (line: [(Int, Int)]) -> LeapCapture.Line in
            .init(points: line.map { point($0.0, $0.1) }, circular: false)
        }
        let points: [LeapPoint] = (0..<25).map { (index: Int) -> LeapPoint in
            .init(x: Double(index % 5 - 2) / 2, y: Double(index / 5 - 2) / 2)
        }
        return LeapBoardSpec(
            rules: .init(nodeCount: 25, losingCount: 0, compulsory: false, chains: false, lines: lines),
            initial: .init(mover: bits(Array(15..<25)), other: bits(Array(0..<10))),
            points: points, segments: lines.map { [$0.points.first!, $0.points.last!] }, rings: [],
            minimumOwn: 3, maximumOpposing: 3, plies: 200)
    }()
}

extension LeapGame {
    private var spec: LeapBoardSpec {
        switch self {
        case .pretwa: LeapBoards.pretwa
        case .dashGuti: LeapBoards.dashGuti
        case .terhuchu: LeapBoards.terhuchu
        }
    }
    var rules: LeapCapture { spec.rules }
    var initial: LeapCapture.Board { spec.initial }
    public var points: [LeapPoint] { spec.points }
    public var segments: [[Int]] { spec.segments }
    public var rings: [Double] { spec.rings }
    /// A side with this few stones has lost.
    public var losingCount: Int { spec.rules.losingCount }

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

    func candidate(seed: UInt64, band: Difficulty) -> Candidate? {
        guard let depth = Self.turns(for: band) else { return nil }
        let spec = self.spec, rules = spec.rules
        var rng = SeededRandom(seed: seed)
        for _ in 0..<400 {
            var board = spec.initial, history = [LeapCapture.Turn]()
            for _ in 0..<spec.plies {
                let mine = board.mover.nonzeroBitCount, theirs = board.other.nonzeroBitCount
                guard mine > rules.losingCount, theirs > rules.losingCount else { break }
                // Half the qualifying positions are passed over, so that
                // different seeds rarely land on the same board.
                if mine >= spec.minimumOwn, theirs <= spec.maximumOpposing,
                   rules.winningDepth(board, limit: depth) == depth, rng.int(below: 2) == 0 {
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
                // Where leaping is optional, prefer it, or games never thin out.
                if !rules.compulsory, rng.int(below: 100) < 70 {
                    let taking = choices.filter { $0.board.other.nonzeroBitCount < theirs }
                    if !taking.isEmpty { choices = taking }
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
public struct LeapPuzzle: Equatable, Sendable {
    public let game: LeapGame
    public let seed: UInt64
    public let recipeVersion: Int
    public let difficulty: Difficulty
    fileprivate let root: LeapCapture.Board
    public var player: [Int] { LeapCapture.points(root.mover) }
    public var defender: [Int] { LeapCapture.points(root.other) }
}

public struct LeapHop: Equatable, Sendable {
    public let from: Int
    public let to: Int
    public let captured: Int?
    fileprivate init(_ hop: LeapCapture.Hop) {
        from = hop.from; to = hop.to; captured = hop.over
    }
}

public enum LeapGenerator {
    public static let recipeVersion = 1
    public static let supportedDifficulties: [Difficulty] = [.beginner, .easy, .medium]
    public static func generate(game: LeapGame, difficulty: Difficulty, seed: UInt64) -> LeapPuzzle? {
        guard let candidate = game.candidate(seed: seed, band: difficulty) else { return nil }
        return .init(game: game, seed: seed, recipeVersion: recipeVersion, difficulty: difficulty, root: candidate.board)
    }
    public static func replay(game: LeapGame, recipeVersion: Int, difficulty: Difficulty, seed: UInt64) -> LeapPuzzle? {
        guard recipeVersion == Self.recipeVersion else { return nil }
        return generate(game: game, difficulty: difficulty, seed: seed)
    }
}

public struct LeapSession: Sendable {
    public enum Status: String, Sendable { case playing, won, failed }
    public struct Transition: Equatable, Sendable {
        public let hop: LeapHop
        /// The opponent's whole turn, empty while the player's turn continues.
        public let reply: [LeapHop]
        public let status: Status
    }
    private static let budget = 400_000
    public let puzzle: LeapPuzzle
    private var board: LeapCapture.Board
    public private(set) var status: Status = .playing
    /// Player turns left, including one in progress.
    public private(set) var remaining: Int
    /// The stone that must keep capturing, if the turn is part way through.
    public private(set) var active: Int?
    public var player: [Int] { LeapCapture.points(board.mover) }
    public var defender: [Int] { LeapCapture.points(board.other) }

    public init(puzzle: LeapPuzzle) {
        self.puzzle = puzzle
        board = puzzle.root
        remaining = LeapGame.turns(for: puzzle.difficulty) ?? 1
    }

    private var legalHops: [LeapCapture.Hop] {
        guard status == .playing else { return [] }
        if let active { return puzzle.game.rules.captures(board, from: active) }
        return puzzle.game.rules.openings(board)
    }
    public var legal: [LeapHop] { legalHops.map(LeapHop.init) }

    /// The first hop of a turn that still wins, or nil if none does.
    public var hint: LeapHop? {
        guard status == .playing else { return nil }
        let rules = puzzle.game.rules
        var budget = Self.budget
        for turn in rules.turns(board, active: active)
        where rules.forces(turn.board, turns: remaining, budget: &budget) == true {
            return LeapHop(turn.hops[0])
        }
        return nil
    }

    public mutating func play(from: Int, to: Int) -> Transition? {
        guard let hop = legalHops.first(where: { $0.from == from && $0.to == to }) else { return nil }
        let rules = puzzle.game.rules
        board = rules.apply(board, hop)
        if rules.continues(board, after: hop) {
            active = to
            return .init(hop: LeapHop(hop), reply: [], status: status)
        }
        active = nil
        remaining -= 1
        if rules.won(board) {
            status = .won
        } else if remaining == 0 {
            status = .failed
        }
        guard status == .playing else { return .init(hop: LeapHop(hop), reply: [], status: status) }
        // `won` above rules out an opponent with no turn.
        let reply = defence(rules.turns(board.swapped))
        board = reply.board.swapped
        if rules.won(reply.board) { status = .failed }
        return .init(hop: LeapHop(hop), reply: reply.hops.map(LeapHop.init), status: status)
    }

    /// The opponent wins at once if it can. Otherwise it takes a turn after which
    /// no win can be forced in the turns left, so a wrong choice cannot be
    /// rescued; among those (or all, if none) it leaves the fewest immediate
    /// wins. Enumeration order settles ties.
    private func defence(_ replies: [LeapCapture.Turn]) -> LeapCapture.Turn {
        let rules = puzzle.game.rules
        if let winning = replies.first(where: { rules.won($0.board) }) { return winning }
        let refuting = replies.filter { reply in
            var budget = Self.budget
            return rules.canForce(reply.board.swapped, turns: remaining, budget: &budget) == false
        }
        let pool = refuting.isEmpty ? replies : refuting
        func threats(_ reply: LeapCapture.Turn) -> Int {
            rules.turns(reply.board.swapped).filter { rules.won($0.board) }.count
        }
        return pool.min { threats($0) < threats($1) }!
    }
}
