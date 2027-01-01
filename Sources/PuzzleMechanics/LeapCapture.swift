import Foundation

/// Neutral capture-by-leaping on a graph of straight and circular lines. The
/// two sides move alike. A stone steps to an adjacent empty point, or leaps an
/// adjacent enemy stone to the empty point beyond it on the same line. A game
/// says whether an available leap must be taken and whether the leaping stone
/// keeps leaping. A side wins when the other is down to `losingCount` stones or
/// cannot move.
package struct LeapCapture: Sendable {
    package struct Line: Sendable {
        let points: [Int]
        let circular: Bool
    }
    package struct Hop: Hashable, Sendable {
        let from: Int
        let to: Int
        let over: Int?
    }
    /// Stones seen from the side about to move or that has just moved.
    package struct Board: Hashable, Sendable {
        var mover: UInt64
        var other: UInt64
        var swapped: Board { .init(mover: other, other: mover) }
    }
    package struct Turn: Equatable, Sendable {
        let hops: [Hop]
        let board: Board
    }

    let nodeCount: Int
    let losingCount: Int
    let compulsory: Bool
    let chains: Bool
    let adjacent: [[Int]]
    private let leaps: [[Hop]]

    init(nodeCount: Int, losingCount: Int, compulsory: Bool, chains: Bool, lines: [Line]) {
        var near = [Set<Int>](repeating: [], count: nodeCount)
        var jumps = [Set<Hop>](repeating: [], count: nodeCount)
        for line in lines {
            let n = line.points.count
            for i in 0..<(line.circular ? n : n - 1) {
                let a = line.points[i], b = line.points[(i + 1) % n]
                near[a].insert(b); near[b].insert(a)
            }
            for i in 0..<(line.circular ? n : n - 2) {
                let a = line.points[i], b = line.points[(i + 1) % n], c = line.points[(i + 2) % n]
                jumps[a].insert(.init(from: a, to: c, over: b))
                jumps[c].insert(.init(from: c, to: a, over: b))
            }
        }
        self.nodeCount = nodeCount
        self.losingCount = losingCount
        self.compulsory = compulsory
        self.chains = chains
        adjacent = near.map { $0.sorted() }
        leaps = jumps.map { $0.sorted { ($0.to, $0.over ?? 0) < ($1.to, $1.over ?? 0) } }
    }

    static func points(_ bits: UInt64) -> [Int] {
        var rest = bits, result = [Int]()
        while rest != 0 {
            result.append(rest.trailingZeroBitCount)
            rest &= rest - 1
        }
        return result
    }
    private static func bit(_ i: Int) -> UInt64 { 1 << UInt64(i) }

    func captures(_ board: Board, from: Int) -> [Hop] {
        guard board.mover & Self.bit(from) != 0 else { return [] }
        let occupied = board.mover | board.other
        return leaps[from].filter {
            board.other & Self.bit($0.over!) != 0 && occupied & Self.bit($0.to) == 0
        }
    }

    /// Single hops the mover may make at the start of a turn.
    func openings(_ board: Board) -> [Hop] {
        let stones = Self.points(board.mover)
        let leaping = stones.flatMap { captures(board, from: $0) }
        if compulsory && !leaping.isEmpty { return leaping }
        let occupied = board.mover | board.other
        return leaping + stones.flatMap { from in
            adjacent[from].filter { occupied & Self.bit($0) == 0 }.map { Hop(from: from, to: $0, over: nil) }
        }
    }

    func apply(_ board: Board, _ hop: Hop) -> Board {
        .init(mover: board.mover ^ Self.bit(hop.from) ^ Self.bit(hop.to),
              other: hop.over.map { board.other & ~Self.bit($0) } ?? board.other)
    }

    /// Whether the turn goes on after `hop`, which left `board`.
    func continues(_ board: Board, after hop: Hop) -> Bool {
        chains && hop.over != nil && !captures(board, from: hop.to).isEmpty
    }

    /// Every complete turn, one per distinct resulting board. `active` limits
    /// them to the rest of a turn whose stone must keep leaping.
    func turns(_ board: Board, active: Int? = nil) -> [Turn] {
        var seen = Set<Board>(), result = [Turn]()
        func extend(_ current: Board, _ hops: [Hop]) {
            if let last = hops.last, continues(current, after: last) {
                for hop in captures(current, from: last.to) { extend(apply(current, hop), hops + [hop]) }
            } else if seen.insert(current).inserted {
                result.append(.init(hops: hops, board: current))
            }
        }
        for hop in active.map({ captures(board, from: $0) }) ?? openings(board) {
            extend(apply(board, hop), [hop])
        }
        return result
    }

    /// Whether the side that has just moved has won.
    func won(_ board: Board) -> Bool {
        board.other.nonzeroBitCount <= losingCount || openings(board.swapped).isEmpty
    }

    /// Whether the mover can force a win within `turns` of its own turns against
    /// every legal reply. Nil when the budget runs out.
    func canForce(_ board: Board, turns: Int, budget: inout Int) -> Bool? {
        for turn in self.turns(board) {
            guard let found = forces(turn.board, turns: turns, budget: &budget) else { return nil }
            if found { return true }
        }
        return false
    }

    /// `canForce` for a turn already taken: `board` is what the mover left.
    func forces(_ board: Board, turns: Int, budget: inout Int) -> Bool? {
        guard budget > 0 else { return nil }
        budget -= 1
        if won(board) { return true }
        guard turns > 1 else { return false }
        for reply in self.turns(board.swapped) {
            if won(reply.board) { return false }
            guard let found = canForce(reply.board.swapped, turns: turns - 1, budget: &budget) else { return nil }
            if !found { return false }
        }
        return true
    }

    /// The number of own turns a puzzle needs, when exactly one turn reaches the
    /// win in that many and none reaches it in fewer. A direct win needs a real
    /// choice between two turns, a deeper one between three.
    func winningDepth(_ board: Board, limit: Int = 3, budget: Int = 40_000) -> Int? {
        let choices = turns(board)
        guard choices.count > 1 else { return nil }
        var remaining = budget
        for depth in 1...max(1, limit) {
            var found = 0
            for turn in choices {
                guard let forced = forces(turn.board, turns: depth, budget: &remaining) else { return nil }
                if forced { found += 1 }
            }
            if found > 0 { return found == 1 && (depth == 1 || choices.count > 2) ? depth : nil }
        }
        return nil
    }
}
