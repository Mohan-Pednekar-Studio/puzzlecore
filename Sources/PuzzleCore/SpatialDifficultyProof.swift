import Foundation

/// Spatial deductions use the actual published outline, visible pieces and
/// walls. Placement count, corridor length and board area measure workload,
/// not the provisional reasoning tier.
enum SpatialDifficultyProof {
    struct Result {
        var status: LogicalDifficultyCalibration.Status
        var band: Difficulty? = nil
        var depth: Int? = nil
        var alternatives = 0
        var decisions = 0
        var operations = 0
    }

    static func assess(_ p: Puzzle, operationLimit: Int) -> Result {
        p.kind == .maze ? maze(p, limit: max(0, operationLimit)) : shape(p, limit: max(0, operationLimit))
    }

    private static func maze(_ p: Puzzle, limit: Int) -> Result {
        let n = p.size
        guard let layout = p.layout, Maze.countRoutes(n: n, layout: layout) == 1 else {
            return Result(status: .invalidBoard)
        }
        let ends = Maze.openings(n: n, layout: layout)
        guard p.givens.indices.allSatisfy({ ends.contains($0) ? p.givens[$0] == 1 : p.givens[$0] == nil }) else {
            return Result(status: .invalidBoard)
        }
        // A perfect maze has a single route. Remove any non-endpoint leaf,
        // iteratively. This proves all discarded branches cannot reach the exit.
        // Suppress degree-two corridor cells when counting choice points.
        let adjacency = layout.indices.map { Maze.neighbors($0, n: n, layout: layout) }
        var degree = adjacency.map { $0.count }
        var removed = [Bool](repeating: false, count: layout.count)
        var queue = degree.indices.filter { degree[$0] == 1 && !ends.contains($0) }
        var i = 0, operations = 0
        while i < queue.count {
            guard operations < limit else { return Result(status: .outsideProofBudget, operations: operations) }
            operations += 1
            let cell = queue[i]; i += 1
            guard !removed[cell] else { continue }
            removed[cell] = true
            for next in adjacency[cell] where !removed[next] {
                degree[next] -= 1
                if degree[next] == 1 && !ends.contains(next) { queue.append(next) }
            }
        }
        guard operations + layout.count <= limit else { return Result(status: .outsideProofBudget, operations: limit) }
        operations += layout.count
        let path = removed.map { $0 ? 0 : 1 }
        guard path == p.solution else { return Result(status: .invalidBoard, operations: operations) }
        let forks = adjacency.indices.filter { !removed[$0] && adjacency[$0].contains(where: { removed[$0] }) }
        // A dead branch with no further fork can be followed visually to its
        // endpoint, however long or winding. Rejecting a branch that itself
        // branches requires combining multiple route choices. Both remain
        // low tiers: neither the route length nor repeated simple forks can
        // inflate a maze into a high-league reasoning challenge.
        let nestedFork = adjacency.indices.contains { removed[$0] && adjacency[$0].count > 2 }
        return Result(status: .measured, band: nestedFork ? .easy : .beginner, depth: 0,
                      alternatives: forks.count, decisions: forks.count, operations: operations)
    }

    private typealias Domains = [[UInt64]]
    private enum Outcome: Equatable { case solved, contradiction, stalled, exhausted }
    private struct Work {
        var budget: Int
        var alternatives = 0
        var decisions = Set<Int>()
        mutating func spend(_ n: Int = 1) -> Bool {
            if budget < n { budget = 0; return false }
            budget -= n; return true
        }
    }

    private static func shape(_ p: Puzzle, limit: Int) -> Result {
        let n = p.size
        guard (2...8).contains(n), p.solution.allSatisfy({ (0...n*n).contains($0) }),
              p.givens.allSatisfy({ $0 == nil || $0 == 0 }),
              ShapeFit.isValidSolution(n: n, p.solution, givens: p.givens) else {
            return Result(status: .invalidBoard)
        }
        let region = p.givens.indices.reduce(UInt64(0)) { value, i in
            p.givens[i] == nil ? value | (UInt64(1) << i) : value
        }
        // These shapes and their identity are visible in the piece tray. Only
        // normalized orientations enter the proof, never the answer positions.
        let pieces = ShapeFit.pieces(of: p.solution, n: n)
        var initial = Domains(), work = Work(budget: limit)
        for piece in pieces {
            var placements = Set<UInt64>()
            for orientation in ShapeFit.orientations(piece) {
                let maxR = orientation.map(\.row).max() ?? n
                let maxC = orientation.map(\.column).max() ?? n
                guard maxR < n, maxC < n else { continue }
                for row in 0..<(n-maxR) {
                    for col in 0..<(n-maxC) {
                        guard work.spend() else { return Result(status: .outsideProofBudget, operations: limit) }
                        var mask: UInt64 = 0
                        for point in orientation { mask |= UInt64(1) << ((row+point.row)*n+col+point.column) }
                        if (mask & region) == mask { placements.insert(mask) }
                    }
                }
            }
            initial.append(placements.sorted())
        }
        for strategy in LogicalDifficultyCalibration.strategies {
            var domains = initial
            work.alternatives = 0; work.decisions = []
            let outcome = solve(&domains, region: region, combined: strategy.combined,
                                trialCombined: strategy.trialCombined, depth: strategy.depth, work: &work)
            let used = limit-work.budget
            switch outcome {
            case .solved:
                let answer = p.solution.indices.reduce(into: [UInt64](repeating: 0, count: pieces.count)) { a, i in
                    if p.solution[i] > 0 { a[p.solution[i]-1] |= UInt64(1) << i }
                }
                guard domains.map({ $0[0] }) == answer else { return Result(status: .invalidBoard, operations: used) }
                return Result(status: .measured, band: strategy.band, depth: strategy.depth,
                              alternatives: work.alternatives, decisions: work.decisions.count, operations: used)
            case .contradiction: return Result(status: .invalidBoard, operations: used)
            case .exhausted: return Result(status: .outsideProofBudget, operations: used)
            case .stalled: continue
            }
        }
        return Result(status: .outsideProofBudget, operations: limit-work.budget)
    }

    private static func solve(_ d: inout Domains, region: UInt64, combined: Bool,
                              trialCombined: Bool, depth: Int, work: inout Work) -> Outcome {
        while true {
            guard work.spend() else { return .exhausted }
            if d.contains(where: { $0.isEmpty }) { return .contradiction }
            let before = d
            // A placed/forced piece excludes overlapping placements of every
            // other piece. Resolve single positions before combination rules.
            for a in d.indices where d[a].count == 1 {
                let fixed = d[a][0]
                for b in d.indices where a != b {
                    guard work.spend(d[b].count) else { return .exhausted }
                    d[b].removeAll { $0 & fixed != 0 }
                }
            }
            if d.contains(where: { $0.isEmpty }) { return .contradiction }
            if d.allSatisfy({ $0.count == 1 }) {
                return d.reduce(UInt64(0)) { $0 | $1[0] } == region ? .solved : .contradiction
            }
            if combined {
                // Find cells that only one piece can cover and force that
                // piece to cover the cell, even when its location is ambiguous.
                var cells = region
                while cells != 0 {
                    let bit = UInt64(1) << cells.trailingZeroBitCount
                    cells &= ~bit
                    guard work.spend(d.reduce(0, { $0+$1.count })) else { return .exhausted }
                    let owners = d.indices.filter { index in d[index].contains { $0 & bit != 0 } }
                    if owners.isEmpty { return .contradiction }
                    if owners.count == 1 { d[owners[0]].removeAll { $0 & bit == 0 } }
                }
                // Support against each interacting piece; not a hidden tiling.
                for a in d.indices {
                    var retained = [UInt64]()
                    for placement in d[a] {
                        var viable = true
                        for b in d.indices where a != b {
                            guard work.spend(d[b].count) else { return .exhausted }
                            if !d[b].contains(where: { $0 & placement == 0 }) { viable = false; break }
                        }
                        if viable { retained.append(placement) }
                    }
                    d[a] = retained
                }
            }
            if d.contains(where: { $0.isEmpty }) { return .contradiction }
            if d != before {
                for a in d.indices where d[a].count == 1 && before[a].count > 1 { work.decisions.insert(a) }
                continue
            }
            guard depth > 0 else { return .stalled }
            // Prove one placement impossible, never adopt a speculative answer.
            // Recursive failed alternatives only add complexity when necessary.
            let order = d.indices.filter { d[$0].count > 1 }.sorted {
                d[$0].count == d[$1].count ? $0 < $1 : d[$0].count < d[$1].count
            }
            var changed = false
            outer: for a in order {
                for placement in d[a] {
                    var trial = d, nested = work
                    trial[a] = [placement]
                    let outcome = solve(&trial, region: region, combined: trialCombined,
                                        trialCombined: trialCombined, depth: depth-1, work: &nested)
                    work.budget = nested.budget
                    if outcome == .exhausted { return .exhausted }
                    if outcome == .contradiction {
                        d[a].removeAll { $0 == placement }
                        work.alternatives += 1; work.decisions.insert(a)
                        changed = true; break outer
                    }
                }
            }
            if !changed { return .stalled }
        }
    }
}
