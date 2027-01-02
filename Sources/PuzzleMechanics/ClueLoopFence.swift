import Foundation

/// Stable literal edges: row-major horizontal edges followed by row-major
/// vertical edges, with row-major vertex and cell indices.
public struct ClueLoopEdge: Codable, Equatable, Sendable {
    public let id: Int
    public let from: Int
    public let to: Int
}
public struct ClueLoopCell: Codable, Equatable, Sendable {
    public let id: Int
    /// Clockwise from top: top, right, bottom, left.
    public let edges: [Int]
}
public enum ClueLoopMark: Int, Codable, Equatable, Sendable {
    case unset = -1, excluded = 0, selected = 1
}

/// Compact 3 × 3 cell recipe, with an independently exhaustive finite
/// solution universe. Larger shapes require a new recipe.
public enum ClueLoopFence {
    public static let recipeVersion = 1
    public static let rows = 3
    public static let columns = 3
    public static let vertexColumns = columns + 1
    public static let vertexCount = (rows + 1) * vertexColumns
    public static let supportedDifficulties: [Difficulty] = [.beginner, .easy]
    public static let edges: [ClueLoopEdge] = {
        var result: [ClueLoopEdge] = []
        for r in 0...rows {
            for c in 0..<columns {
                let v = r * vertexColumns + c
                result.append(.init(id: result.count, from: v, to: v + 1))
            }
        }
        for r in 0..<rows {
            for c in 0...columns {
                let v = r * vertexColumns + c
                result.append(.init(id: result.count, from: v, to: v + vertexColumns))
            }
        }
        return result
    }()
    public static let cells: [ClueLoopCell] = {
        let hCount = (rows + 1) * columns
        return (0..<rows * columns).map { cell in
            let r = cell / columns, c = cell % columns
            return .init(id: cell, edges: [r * columns + c,
                hCount + r * vertexColumns + c + 1,
                (r + 1) * columns + c, hCount + r * vertexColumns + c])
        }
    }()
    static let incident: [[Int]] = (0..<vertexCount).map { v in
        edges.filter { $0.from == v || $0.to == v }.map(\.id)
    }
    private static let allMask = (UInt32(1) << edges.count) - 1
    private static func bit(_ edge: Int) -> UInt32 { UInt32(1) << edge }
    private static func mask(_ ids: [Int]) -> UInt32 { ids.reduce(0) { $0 | bit($1) } }
    private static let incidentMasks = incident.map(mask)
    private static let cellMasks = cells.map { mask($0.edges) }

    /// Rule validation: vertices have degree zero or two and all selected
    /// edges are connected, rejecting branches, empty or multiple cycles.
    static func isSimpleCycle(_ selected: UInt32) -> Bool {
        guard selected != 0, selected & ~allMask == 0 else { return false }
        for m in incidentMasks {
            let degree = (m & selected).nonzeroBitCount
            if degree != 0 && degree != 2 { return false }
        }
        guard let first = edges.first(where: { selected & bit($0.id) != 0 }) else { return false }
        var visited: UInt32 = 0
        var stack = [first.from]
        while let v = stack.popLast() {
            for id in incident[v] where selected & bit(id) != 0 && visited & bit(id) == 0 {
                visited |= bit(id)
                let edge = edges[id]
                stack.append(edge.from == v ? edge.to : edge.from)
            }
        }
        return visited == selected
    }

    /// Every simple orthogonal cycle on this grid is the boundary of its
    /// enclosed unit cells. XOR cancels shared interior edges. Enumerate every
    /// nonempty cell subset, independently of the logical deduction solver.
    private static let universe: [UInt32] = {
        (1..<(1 << cells.count)).compactMap { subset in
            var boundary: UInt32 = 0
            for c in cells.indices where subset & (1 << c) != 0 { boundary ^= cellMasks[c] }
            return isSimpleCycle(boundary) ? boundary : nil
        }
    }()
    static func matches(_ clues: [Int?], _ fixed: [ClueLoopMark], limit: Int = 2) -> [UInt32] {
        guard validShape(clues, fixed), limit > 0 else { return [] }
        let plus = mask(fixed.indices.filter { fixed[$0] == .selected })
        let minus = mask(fixed.indices.filter { fixed[$0] == .excluded })
        var found: [UInt32] = []
        for candidate in universe where candidate & plus == plus && candidate & minus == 0 {
            if clues.indices.allSatisfy({ c in
                clues[c].map { (candidate & cellMasks[c]).nonzeroBitCount == $0 } ?? true
            }) {
                found.append(candidate)
                if found.count == limit { break }
            }
        }
        return found
    }
    static func validShape(_ clues: [Int?], _ marks: [ClueLoopMark]) -> Bool {
        clues.count == cells.count && marks.count == edges.count &&
        clues.allSatisfy { $0.map { (0...4).contains($0) } ?? true }
    }
    static func marks(_ selected: UInt32) -> [ClueLoopMark] {
        edges.indices.map { selected & bit($0) != 0 ? .selected : .excluded }
    }
    static func clueNumbers(_ selected: UInt32) -> [Int] {
        cellMasks.map { (selected & $0).nonzeroBitCount }
    }

    // Bounded fixed-point clue/degree propagation and terminal-cycle closure.
    // Combined reasoning applies overlapping cardinality constraints directly,
    // without hypothetical branches; this is the common depth-zero Easy tier.
    private enum Propagation { case invalid, exhausted, fixed([ClueLoopMark]) }
    private struct Constraint {
        let ids: [Int]
        let allowed: [Int]
    }
    private static func propagate(_ initial: [ClueLoopMark], clues: [Int?],
                                  combined: Bool, budget: inout Int) -> Propagation {
        var state = initial
        let constraints = cells.compactMap { cell in
            clues[cell.id].map { Constraint(ids: cell.edges, allowed: [$0]) }
        } + incident.map { Constraint(ids: $0, allowed: [0, 2]) }
        while true {
            guard budget > 0 else { return .exhausted }
            budget -= 1
            let before = state
            for constraint in constraints {
                guard budget > 0 else { return .exhausted }
                budget -= 1
                let selected = constraint.ids.filter { state[$0] == .selected }.count
                let unknown = constraint.ids.filter { state[$0] == .unset }
                let feasible = constraint.allowed.filter { $0 >= selected && $0 <= selected + unknown.count }
                guard let min = feasible.min(), let max = feasible.max() else { return .invalid }
                if max == selected { for id in unknown { state[id] = .excluded } }
                else if min == selected + unknown.count { for id in unknown { state[id] = .selected } }
            }
            let selected = mask(state.indices.filter { state[$0] == .selected })
            if isSimpleCycle(selected) {
                for id in state.indices where state[id] == .unset { state[id] = .excluded }
            }
            if combined {
                for i in constraints.indices {
                    for j in constraints.indices where j > i {
                        guard budget > 0 else { return .exhausted }
                        budget -= 1
                        let a = constraints[i], b = constraints[j]
                        let common = a.ids.filter { b.ids.contains($0) && state[$0] == .unset }
                        if common.isEmpty { continue }
                        let onlyA = a.ids.filter { !b.ids.contains($0) && state[$0] == .unset }
                        let onlyB = b.ids.filter { !a.ids.contains($0) && state[$0] == .unset }
                        let fixedA = a.ids.filter { state[$0] == .selected }.count
                        let fixedB = b.ids.filter { state[$0] == .selected }.count
                        // Shared unknown count x and exclusive counts y/z must
                        // simultaneously meet both original cardinalities.
                        // This is direct intersection, not recursive trials.
                        var possibilities = [[Int]]()
                        for x in 0...common.count {
                            for y in 0...onlyA.count where a.allowed.contains(fixedA + x + y) {
                                for z in 0...onlyB.count where b.allowed.contains(fixedB + x + z) {
                                    guard budget > 0 else { return .exhausted }
                                    budget -= 1
                                    possibilities.append([x, y, z])
                                }
                            }
                        }
                        guard !possibilities.isEmpty else { return .invalid }
                        for (index, group) in [common, onlyA, onlyB].enumerated() where !group.isEmpty {
                            if possibilities.allSatisfy({ $0[index] == 0 }) {
                                for id in group { state[id] = .excluded }
                            } else if possibilities.allSatisfy({ $0[index] == group.count }) {
                                for id in group { state[id] = .selected }
                            }
                        }
                    }
                }
            }
            if state == before { return .fixed(state) }
        }
    }
    static func deduce(_ fixed: [ClueLoopMark], clues: [Int?], combined: Bool,
                       operationLimit: Int = LogicalDifficultyCalibration.maxOperations) -> [ClueLoopMark]? {
        guard validShape(clues, fixed), operationLimit > 0 else { return nil }
        var budget = operationLimit
        if case let .fixed(result) = propagate(fixed, clues: clues, combined: combined, budget: &budget) {
            return result
        }
        return nil
    }
    static func classify(_ clues: [Int?], _ fixed: [ClueLoopMark]) -> Difficulty? {
        let found = matches(clues, fixed)
        guard found.count == 1 else { return nil }
        let answer = marks(found[0])
        for strategy in LogicalDifficultyCalibration.strategies.prefix(2) {
            if deduce(fixed, clues: clues, combined: strategy.combined) == answer { return strategy.band }
        }
        return nil
    }
    public static func generate(difficulty: Difficulty, seed: UInt64) -> ClueLoopPuzzle? {
        guard supportedDifficulties.contains(difficulty) else { return nil }
        var rng = SeededRandom(seed: Seeds.combine(seed, Seeds.code(for: "clue-loop-fence-v1"),
                                                   Seeds.code(for: difficulty)))
        for _ in 0..<256 {
            let selected = universe[rng.int(below: universe.count)]
            let numbers = clueNumbers(selected), answer = marks(selected)
            let shown = Set(rng.shuffled(Array(cells.indices)).prefix(4 + rng.int(below: 6)))
            let given = Set(rng.shuffled(Array(edges.indices)).prefix(rng.int(below: 7)))
            let clues = numbers.indices.map { shown.contains($0) ? numbers[$0] : nil }
            let fixed = answer.indices.map { given.contains($0) ? answer[$0] : .unset }
            guard answer.indices.contains(where: { answer[$0] == .selected && fixed[$0] == .unset }) else { continue }
            if classify(clues, fixed) == difficulty {
                return .init(seed: seed, recipeVersion: recipeVersion, difficulty: difficulty,
                             clues: clues, fixed: fixed)
            }
        }
        return nil // bounded failure; no unqualified or substitute board
    }
    public static func replay(recipeVersion: Int, difficulty: Difficulty,
                              seed: UInt64) -> ClueLoopPuzzle? {
        guard recipeVersion == Self.recipeVersion else { return nil }
        return generate(difficulty: difficulty, seed: seed)
    }
}

public struct ClueLoopPuzzle: Equatable, Sendable {
    public let seed: UInt64
    public let recipeVersion: Int
    public let difficulty: Difficulty
    public let clues: [Int?]
    public let fixed: [ClueLoopMark]
    /// Real rule satisfaction, no reference answer vector. Unused edges may
    /// remain unmarked if the selected cycle is correct.
    public func isSolved(_ marks: [ClueLoopMark]) -> Bool {
        guard ClueLoopFence.validShape(clues, fixed), ClueLoopFence.validShape(clues, marks),
              zip(fixed, marks).allSatisfy({ $0 == .unset || $0 == $1 }) else { return false }
        let selected = marks.indices.reduce(UInt32(0)) { $0 | (marks[$1] == .selected ? UInt32(1) << $1 : 0) }
        guard ClueLoopFence.isSimpleCycle(selected) else { return false }
        let numbers = ClueLoopFence.clueNumbers(selected)
        return clues.indices.allSatisfy { clues[$0] == nil || clues[$0] == numbers[$0] }
    }
}
public struct ClueLoopInput: Codable, Equatable, Sendable {
    public let edge: Int
    public let mark: ClueLoopMark
    public init(edge: Int, mark: ClueLoopMark) { self.edge = edge; self.mark = mark }
}
/// Input history only; replay rejects corrupt/illegal/no-op histories.
public struct ClueLoopRecord: Codable, Equatable, Sendable {
    public let recipeVersion: Int
    public let difficulty: Difficulty
    public let seed: UInt64
    public let inputs: [ClueLoopInput]
}
public struct ClueLoopSession: Sendable {
    public let puzzle: ClueLoopPuzzle
    public private(set) var marks: [ClueLoopMark]
    public private(set) var inputs: [ClueLoopInput] = []
    public init(puzzle: ClueLoopPuzzle) { self.puzzle = puzzle; marks = puzzle.fixed }
    public var isSolved: Bool { puzzle.isSolved(marks) }
    public var record: ClueLoopRecord {
        .init(recipeVersion: puzzle.recipeVersion, difficulty: puzzle.difficulty,
              seed: puzzle.seed, inputs: inputs)
    }
    @discardableResult
    public mutating func apply(_ input: ClueLoopInput) -> Bool {
        guard !isSolved, marks.indices.contains(input.edge), puzzle.fixed[input.edge] == .unset,
              marks[input.edge] != input.mark, inputs.count < 4096 else { return false }
        marks[input.edge] = input.mark
        inputs.append(input)
        return true
    }
    @discardableResult
    public mutating func undo() -> Bool {
        guard !inputs.isEmpty else { return false }
        inputs.removeLast()
        marks = puzzle.fixed
        for input in inputs { marks[input.edge] = input.mark }
        return true
    }
    public mutating func restart() { marks = puzzle.fixed; inputs = [] }
    public static func restore(_ record: ClueLoopRecord) -> ClueLoopSession? {
        guard record.inputs.count <= 4096,
              let puzzle = ClueLoopFence.replay(recipeVersion: record.recipeVersion,
                                               difficulty: record.difficulty, seed: record.seed) else { return nil }
        var session = Self(puzzle: puzzle)
        for input in record.inputs {
            guard session.apply(input) else { return nil }
        }
        return session
    }
}
