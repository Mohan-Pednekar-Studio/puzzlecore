import Foundation

/// Neutral nearest-neighbour orthogonal bridge network, recipe 1. No product
/// catalogue, artwork, difficulty admission or answer-bearing payload.
public struct BridgeNetworkIsland: Codable, Equatable, Sendable {
    public let id: Int
    public let row: Int
    public let column: Int
    public let clue: Int
}
public struct BridgeNetworkEdge: Codable, Equatable, Sendable {
    public let id: Int
    public let from: Int
    public let to: Int
}

public enum BridgeNetwork {
    public static let recipeVersion = 1
    public static let size = 5
    public static let maximumHistoryActions = 4096
    public static let supportedDifficulties: [Difficulty] = [.beginner, .easy]
    static let maximumCandidates = 512
    static let proofBudget = LogicalDifficultyCalibration.maxOperations

    /// Row-major island IDs. Horizontal nearest neighbours first, then
    /// vertical nearest neighbours, each in origin-island order.
    struct Graph: Sendable {
        let positions: [Int]
        let edges: [BridgeNetworkEdge]
        let incident: [[Int]]
        let crossings: [[Int]]
        init?(positions: [Int]) {
            guard (2...10).contains(positions.count),
                  positions == Array(Set(positions)).sorted(),
                  positions.allSatisfy({ (0..<(size * size)).contains($0) }) else { return nil }
            self.positions = positions
            var edges = [BridgeNetworkEdge]()
            for horizontal in [true, false] {
                for a in positions.indices {
                    let p = positions[a]
                    if let b = positions.indices.first(where: { b in
                        let q = positions[b]
                        return horizontal ? p / size == q / size && p < q : p % size == q % size && p < q
                    }) {
                        edges.append(.init(id: edges.count, from: a, to: b))
                    }
                }
            }
            self.edges = edges
            incident = positions.indices.map { i in edges.indices.filter { edges[$0].from == i || edges[$0].to == i } }
            crossings = edges.indices.map { i in edges.indices.filter { j in
                let a = positions[edges[i].from], b = positions[edges[i].to]
                let c = positions[edges[j].from], d = positions[edges[j].to]
                // Strict interior intersection; shared endpoints are permitted.
                if a / size == b / size, c % size == d % size {
                    return a % size < c % size && c % size < b % size && c / size < a / size && a / size < d / size
                }
                if c / size == d / size, a % size == b % size {
                    return c % size < a % size && a % size < d % size && a / size < c / size && c / size < b / size
                }
                return false
            } }
        }
        func reachable(_ included: [Bool]) -> Set<Int> {
            guard included.count == edges.count else { return [] }
            var reached = Set([0]), work = [0]
            while let node = work.popLast() {
                for i in incident[node] where included[i] {
                    let e = edges[i], next = e.from == node ? e.to : e.from
                    if reached.insert(next).inserted { work.append(next) }
                }
            }
            return reached
        }
        func connected(_ included: [Bool]) -> Bool { reachable(included).count == positions.count }
        func validClues(_ clues: [Int]) -> Bool {
            clues.count == positions.count && clues.indices.allSatisfy { clues[$0] >= 1 && clues[$0] <= 2 * incident[$0].count }
        }
        func validCounts(_ counts: [Int]) -> Bool {
            counts.count == edges.count && counts.allSatisfy { (0...2).contains($0) }
        }
        func degrees(_ counts: [Int]) -> [Int] { incident.map { $0.reduce(0) { $0 + counts[$1] } } }
        func noCrossing(_ counts: [Int]) -> Bool {
            counts.indices.allSatisfy { counts[$0] == 0 || crossings[$0].allSatisfy { counts[$0] == 0 } }
        }
        func complete(_ counts: [Int], clues: [Int]) -> Bool {
            validCounts(counts) && validClues(clues) && noCrossing(counts) && degrees(counts) == clues && connected(counts.map { $0 > 0 })
        }
    }

    // Independent exact search: exhaustive ternary edge assignments, only
    // arithmetic capacity/crossing pruning, then actual connectivity. Stop
    // after two solutions or explicit node exhaustion; never assume uniqueness.
    struct ExactResult: Equatable, Sendable {
        let matches: [[Int]]
        let exhausted: Bool
    }
    static func exact(_ graph: Graph, clues: [Int], nodeLimit: Int = proofBudget) -> ExactResult {
        guard graph.validClues(clues), nodeLimit > 0 else { return .init(matches: [], exhausted: nodeLimit <= 0) }
        var remaining = min(nodeLimit, proofBudget), exhausted = false
        var assignment = Array(repeating: -1, count: graph.edges.count)
        var matches = [[Int]]()
        func blocked(_ edge: Int) -> Bool { graph.crossings[edge].contains { assignment[$0] > 0 } }
        func feasible() -> Bool {
            for n in clues.indices {
                var placed = 0, possible = 0
                for id in graph.incident[n] {
                    let v = assignment[id]
                    if v >= 0 { placed += v }
                    else if !blocked(id) { possible += 2 }
                }
                if placed > clues[n] || placed + possible < clues[n] { return false }
            }
            return true
        }
        func search(_ index: Int) {
            guard matches.count < 2, !exhausted else { return }
            guard remaining > 0 else { exhausted = true; return }
            remaining -= 1
            guard feasible() else { return }
            if index == assignment.count {
                if graph.complete(assignment, clues: clues) { matches.append(assignment) }
                return
            }
            let maximum = blocked(index) ? 0 : 2
            for count in 0...maximum {
                assignment[index] = count
                search(index + 1)
                if matches.count >= 2 || exhausted { break }
            }
            assignment[index] = -1
        }
        search(0)
        return .init(matches: matches, exhausted: exhausted)
    }

    /// Logical bounds only; no hypothetical branches. Beginner uses local
    /// degree/crossing propagation. Easy adds isolated-pair exclusion and
    /// exact parity of a sole possible cut bridge. Same geometry for both bands.
    struct Bounds: Equatable, Sendable {
        var lo: Int = 0
        var hi: Int = 2
    }
    enum Deduction: Equatable, Sendable {
        case fixedPoint([Bounds])
        case invalid
        case exhausted
    }
    static func deduce(_ graph: Graph, clues: [Int], cuts: Bool, operationLimit: Int = proofBudget) -> Deduction {
        guard graph.validClues(clues) else { return .invalid }
        var budget = min(max(0, operationLimit), proofBudget)
        var bounds = Array(repeating: Bounds(), count: graph.edges.count)
        func spend() -> Bool {
            guard budget > 0 else { return false }
            budget -= 1; return true
        }
        while true {
            guard spend() else { return .exhausted }
            let before = bounds
            for node in clues.indices {
                guard spend() else { return .exhausted }
                let ids = graph.incident[node]
                let lower = ids.reduce(0) { $0 + bounds[$1].lo }
                let upper = ids.reduce(0) { $0 + bounds[$1].hi }
                guard lower <= clues[node], clues[node] <= upper else { return .invalid }
                for id in ids {
                    guard spend() else { return .exhausted }
                    // The sums reflect the previous local bounds; tightening
                    // another entry only makes these deductions conservative.
                    let lo = max(bounds[id].lo, clues[node] - (upper - bounds[id].hi))
                    let hi = min(bounds[id].hi, clues[node] - (lower - bounds[id].lo))
                    guard lo <= hi else { return .invalid }
                    bounds[id] = .init(lo: lo, hi: hi)
                }
            }
            for i in bounds.indices where bounds[i].lo > 0 {
                guard spend() else { return .exhausted }
                for j in graph.crossings[i] {
                    guard spend() else { return .exhausted }
                    guard bounds[j].lo == 0 else { return .invalid }
                    bounds[j].hi = 0
                }
            }
            guard spend() else { return .exhausted }
            let possible = bounds.map { $0.hi > 0 }
            guard graph.connected(possible) else { return .invalid }
            if cuts {
                // A bridge saturating both equally numbered endpoints would
                // isolate that pair from all other islands. This is a direct
                // consequence of connectedness, not a guessed move.
                if clues.count > 2 {
                    for e in graph.edges where clues[e.from] == clues[e.to] && clues[e.from] <= 2 {
                        guard spend() else { return .exhausted }
                        bounds[e.id].hi = min(bounds[e.id].hi, clues[e.from] - 1)
                        guard bounds[e.id].lo <= bounds[e.id].hi else { return .invalid }
                    }
                }
                let possibleAfterPairs = bounds.map { $0.hi > 0 }
                guard graph.connected(possibleAfterPairs) else { return .invalid }
                for i in bounds.indices where bounds[i].lo < bounds[i].hi && bounds[i].hi > 0 {
                    guard spend() else { return .exhausted }
                    var without = possibleAfterPairs; without[i] = false
                    let component = graph.reachable(without)
                    if component.count < clues.count {
                        // This is the sole possible cut edge. The sum of the
                        // component clues counts each internal bridge twice;
                        // the outgoing multiplicity must be positive and
                        // have matching parity (one or two).
                        let count = component.reduce(0) { $0 + clues[$1] } % 2 == 0 ? 2 : 1
                        guard bounds[i].lo <= count, count <= bounds[i].hi else { return .invalid }
                        bounds[i] = .init(lo: count, hi: count)
                    }
                }
            }
            if bounds == before { return .fixedPoint(bounds) }
        }
    }
    static func qualification(_ graph: Graph, clues: [Int]) -> Difficulty? {
        let proof = exact(graph, clues: clues)
        guard !proof.exhausted, proof.matches.count == 1 else { return nil }
        func solved(_ result: Deduction) -> Bool {
            guard case let .fixedPoint(bounds) = result, bounds.allSatisfy({ $0.lo == $0.hi }) else { return false }
            return bounds.map(\.lo) == proof.matches[0]
        }
        let local = deduce(graph, clues: clues, cuts: false)
        if solved(local) { return .beginner }
        // Exhaustion or contradiction is not evidence that a harder logical
        // strategy is necessary; only a genuine incomplete fixed point is.
        guard case .fixedPoint = local else { return nil }
        return solved(deduce(graph, clues: clues, cuts: true)) ? .easy : nil
    }

    public static func generate(difficulty: Difficulty, seed: UInt64) -> BridgeNetworkPuzzle? {
        guard supportedDifficulties.contains(difficulty) else { return nil }
        var rng = SeededRandom(seed: Seeds.combine(0x4252_4944_4745_0001, seed, Seeds.code(for: difficulty)))
        for _ in 0..<maximumCandidates {
            let count = 8 + rng.int(below: 3)
            let positions = Array(rng.shuffled(Array(0..<(size * size))).prefix(count)).sorted()
            guard let graph = Graph(positions: positions),
                  graph.connected(Array(repeating: true, count: graph.edges.count)) else { continue }
            var marks = Array(repeating: 0, count: graph.edges.count)
            var labels = Array(positions.indices)
            // Produce an original connected noncrossing candidate, then
            // independently check uniqueness/qualification from public clues.
            for id in rng.shuffled(Array(graph.edges.indices)) {
                let e = graph.edges[id]
                let a = labels[e.from], b = labels[e.to]
                if a == b || graph.crossings[id].contains(where: { marks[$0] > 0 }) { continue }
                marks[id] = 1
                for i in labels.indices where labels[i] == b { labels[i] = a }
            }
            guard Set(labels).count == 1 else { continue }
            for id in rng.shuffled(Array(graph.edges.indices)) where marks[id] == 0 {
                if rng.int(below: 3) == 0 && !graph.crossings[id].contains(where: { marks[$0] > 0 }) { marks[id] = 1 }
            }
            for id in marks.indices where marks[id] > 0 {
                if rng.int(below: 3) == 0 { marks[id] = 2 }
            }
            let clues = graph.degrees(marks)
            guard graph.complete(marks, clues: clues), qualification(graph, clues: clues) == difficulty else { continue }
            let islands = positions.indices.map { i in
                BridgeNetworkIsland(id: i, row: positions[i] / size, column: positions[i] % size, clue: clues[i])
            }
            return .init(seed: seed, recipeVersion: recipeVersion, difficulty: difficulty, islands: islands, edges: graph.edges)
        }
        return nil
    }
    public static func replay(recipeVersion: Int, difficulty: Difficulty, seed: UInt64) -> BridgeNetworkPuzzle? {
        guard recipeVersion == Self.recipeVersion else { return nil }
        return generate(difficulty: difficulty, seed: seed)
    }
}

/// No private/reference solution is stored in this immutable generated puzzle.
public struct BridgeNetworkPuzzle: Equatable, Sendable {
    public let seed: UInt64
    public let recipeVersion: Int
    public let difficulty: Difficulty
    public let islands: [BridgeNetworkIsland]
    public let edges: [BridgeNetworkEdge]
    var graph: BridgeNetwork.Graph? {
        guard islands.indices.allSatisfy({ islands[$0].id == $0 && (0..<BridgeNetwork.size).contains(islands[$0].row) && (0..<BridgeNetwork.size).contains(islands[$0].column) }),
              let graph = BridgeNetwork.Graph(positions: islands.map { $0.row * BridgeNetwork.size + $0.column }), graph.edges == edges else { return nil }
        return graph
    }
    public func isSolved(_ counts: [Int]) -> Bool {
        graph?.complete(counts, clues: islands.map(\.clue)) == true
    }
}
public struct BridgeNetworkInput: Codable, Equatable, Sendable {
    public let edge: Int
    public let count: Int
    public init(edge: Int, count: Int) { self.edge = edge; self.count = count }
}
public struct BridgeNetworkRecord: Codable, Equatable, Sendable {
    public let recipeVersion: Int
    public let difficulty: Difficulty
    public let seed: UInt64
    public let inputs: [BridgeNetworkInput]
    public init(recipeVersion: Int, difficulty: Difficulty, seed: UInt64, inputs: [BridgeNetworkInput]) {
        self.recipeVersion = recipeVersion; self.difficulty = difficulty; self.seed = seed; self.inputs = inputs
    }
}
public struct BridgeNetworkSession: Sendable {
    public let puzzle: BridgeNetworkPuzzle
    public private(set) var counts: [Int]
    public private(set) var inputs: [BridgeNetworkInput] = []
    public init(puzzle: BridgeNetworkPuzzle) {
        self.puzzle = puzzle; counts = Array(repeating: 0, count: puzzle.edges.count)
    }
    public var isSolved: Bool { puzzle.isSolved(counts) }
    public var record: BridgeNetworkRecord {
        .init(recipeVersion: puzzle.recipeVersion, difficulty: puzzle.difficulty, seed: puzzle.seed, inputs: inputs)
    }
    public func canApply(_ input: BridgeNetworkInput) -> Bool {
        guard !isSolved, let graph = puzzle.graph, graph.validCounts(counts),
              counts.indices.contains(input.edge), (0...2).contains(input.count),
              counts[input.edge] != input.count, inputs.count < BridgeNetwork.maximumHistoryActions else { return false }
        return input.count == 0 || !graph.crossings[input.edge].contains { counts[$0] > 0 }
    }
    @discardableResult public mutating func apply(_ input: BridgeNetworkInput) -> Bool {
        guard canApply(input) else { return false }
        counts[input.edge] = input.count; inputs.append(input); return true
    }
    @discardableResult public mutating func undo() -> Bool {
        guard !inputs.isEmpty else { return false }
        inputs.removeLast(); counts = Array(repeating: 0, count: counts.count)
        for input in inputs { counts[input.edge] = input.count }
        return true
    }
    public mutating func restart() { counts = Array(repeating: 0, count: counts.count); inputs = [] }
    public static func restore(_ record: BridgeNetworkRecord) -> BridgeNetworkSession? {
        guard record.inputs.count <= BridgeNetwork.maximumHistoryActions,
              let puzzle = BridgeNetwork.replay(recipeVersion: record.recipeVersion, difficulty: record.difficulty, seed: record.seed) else { return nil }
        var session = Self(puzzle: puzzle)
        for action in record.inputs { guard session.apply(action) else { return nil } }
        return session
    }
}

/// Public geometry and direct present-state feedback only. The renderer
/// chooses scale/focus and calls the same literal edge action.
public struct BridgeNetworkPresentation: Encodable, Equatable, Sendable {
    public let size: Int
    public let islands: [BridgeNetworkIsland]
    public let edges: [BridgeNetworkEdge]
    public let counts: [Int]
    /// Permitted new multiplicities at each literal edge; includes no solver aid.
    public let legalCounts: [[Int]]
    /// Overfilled island clues only. Disconnected partial boards are ordinary play.
    public let islandConflicts: [Int]
    public let solved: Bool
    public let canUndo: Bool
    public init(session: BridgeNetworkSession) {
        size = BridgeNetwork.size; islands = session.puzzle.islands; edges = session.puzzle.edges
        counts = session.counts; solved = session.isSolved; canUndo = !session.inputs.isEmpty
        legalCounts = edges.indices.map { id in (0...2).filter { session.canApply(.init(edge: id, count: $0)) } }
        if let graph = session.puzzle.graph, graph.validCounts(session.counts) {
            let degrees = graph.degrees(session.counts)
            let publicIslands = session.puzzle.islands
            islandConflicts = publicIslands.indices.filter { degrees[$0] > publicIslands[$0].clue }
        } else { islandConflicts = [] }
    }
}
