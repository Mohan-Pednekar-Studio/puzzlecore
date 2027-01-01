import Foundation

/// Shadow planning evidence for publicly visible goal states. Successful
/// certificates replay actual engine moves. A shortest-path solver, nominal
/// tier, move count, and hidden solved positions never assign a difficulty.
/// A failed strategy is not proof that a human could not find an easier one.
enum MoveDifficultyProof {
    private typealias Result = SpatialDifficultyProof.Result
    private typealias State = [Int?]
    private struct Step {
        let move: PuzzleMove
        let state: State
    }
    private struct Work {
        var budget: Int
        var decisions = 0
        var alternatives = 0
        mutating func spend() -> Bool {
            guard budget > 0 else { return false }
            budget -= 1; return true
        }
        mutating func steps(_ p: Puzzle, _ state: State) -> [Step]? {
            var out = [Step]()
            guard spend() else { return nil }
            for move in MoveRules.legalMoves(in: p, entries: state) {
                guard spend() else { return nil }
                if let next = MoveRules.result(of: move, in: p, entries: state) {
                    out.append(Step(move: move, state: next))
                }
            }
            return out
        }
    }

    /// Neutral adversarial-tactical candidate. Same lower planning bands as
    /// other move families: direct completion versus one prerequisite plan.
    /// Proof requires all legal replies, never a favourable opponent.
    static func assessHuntGraph(_ p: HuntGraph.Position, operationLimit: Int = LogicalDifficultyCalibration.maxOperations,
                                turns: Int = 2) -> SpatialDifficultyProof.Result {
        let limit=max(0,operationLimit)
        var budget=limit
        func spend(_ n:Int=1)->Bool { guard budget>=n else {budget=0;return false};budget-=n;return true }
        func result(_ status:LogicalDifficultyCalibration.Status, band:Difficulty?=nil, decisions:Int=0)->SpatialDifficultyProof.Result {
            .init(status:status,band:band,decisions:decisions,operations:limit-budget)
        }
        guard p.valid,p.turn == .hunter,p.reserve==0,p.captures==4,HuntGraph.outcome(p)==nil else {
            return result(.invalidBoard)
        }
        guard spend() else {return result(.outsideProofBudget)}
        let legal=HuntGraph.moves(p)
        var immediate=[HuntGraph.Move]()
        for m in legal {
            guard spend() else {return result(.outsideProofBudget)}
            guard let next=HuntGraph.apply(p,m) else {return result(.invalidBoard)}
            if HuntGraph.outcome(next) == .hunterWins { immediate.append(m) }
        }
        if !immediate.isEmpty {
            // A non-unique starting answer is not a qualified tactic.
            return immediate.count==1 ? result(.measured,band:.beginner) : result(.outsideProofBudget)
        }
        var forced=[HuntGraph.Move]()
        for m in legal {
            guard spend() else {return result(.outsideProofBudget)}
            guard let next=HuntGraph.apply(p,m) else {return result(.invalidBoard)}
            if HuntGraph.outcome(next) != nil {continue}
            let replies=HuntGraph.moves(next)
            if replies.isEmpty {continue}
            var guaranteed=true
            for q in replies {
                guard spend() else {return result(.outsideProofBudget)}
                guard let after=HuntGraph.apply(next,q) else {return result(.invalidBoard)}
                if HuntGraph.outcome(after) != nil {guaranteed=false;break}
                var capture=false
                for r in HuntGraph.moves(after) {
                    guard spend() else {return result(.outsideProofBudget)}
                    guard let finish=HuntGraph.apply(after,r) else {return result(.invalidBoard)}
                    if HuntGraph.outcome(finish) == .hunterWins {capture=true;break}
                }
                if !capture {guaranteed=false;break}
            }
            if guaranteed {forced.append(m)}
        }
        // A necessary prerequisite + forced response certificate, rather than
        // a longer sequence of identical direct captures.
        if forced.count==1 { return result(.measured,band:.easy,decisions:1) }
        guard forced.isEmpty,turns==3 else { return result(.outsideProofBudget) }
        var deep=0
        for m in legal {
            guard spend() else {return result(.outsideProofBudget)}
            if HuntGraph.forces(p,m,turns:3) { deep+=1 }
        }
        return deep==1 ? result(.measured,band:.medium,decisions:2) : result(.outsideProofBudget)
    }

    static func assess(_ p: Puzzle, operationLimit: Int) -> SpatialDifficultyProof.Result {
        // Validate representation without relying on a nominal generation band.
        let valid: Bool
        switch p.kind {
        case .pegSolitaire: valid = PegSolitaire.isWellFormed(p)
        case .sowing: valid = Sowing.isWellFormed(p)
        case .storehouseSowing: valid = StorehouseSowing.isWellFormed(p)
        case .towerOfHanoi: valid = p.size <= 9 && TowerOfHanoi.isWellFormed(p)
        case .waterJugs: valid = WaterJugs.isWellFormed(p)
        case .slidingTiles:
            valid = p.size == 3 && p.givens.allSatisfy { $0 == nil } &&
                p.solution == SlidingTiles.goal && p.layout?.sorted() == Array(0...8)
        default: valid = false
        }
        guard valid else { return Result(status: .invalidBoard) }
        let limit = max(0, operationLimit)
        // Sliding Tiles historically has a label-dependent slack. Assess the
        // board itself here, not that legacy tier artifact or a distance table.
        // Other families have an explicit published move budget.
        let movesAllowed = p.kind == .slidingTiles ? 64 : (p.moveLimit ?? 64)
        let target = p.solution.map(Optional.some)
        let start = p.startEntries
        guard start.allSatisfy({ $0 != nil }), movesAllowed > 0 else { return Result(status: .invalidBoard) }
        if start == target { return Result(status: .invalidBoard) }
        if p.kind == .towerOfHanoi { return hanoi(p, limit: limit, movesAllowed: movesAllowed) }
        if p.kind == .pegSolitaire { return peg(p, limit: limit, target: target) }
        var work = Work(budget: limit)
        // Family-aware monotone goal metrics are public and cheap to inspect:
        // seeds outside the store and clockwise distance, water outside requested allocations, or
        // tile Manhattan displacement. Each certificate strictly improves the
        // same goal metric between plans, so unrelated repetitions do not
        // accumulate additional difficulty. To avoid guessing tied plans,
        // demand one unambiguous best endpoint at the shortest improving horizon.
        func rank(_ state: State) -> Int {
            switch p.kind {
            case .sowing, .storehouseSowing:
                let path = p.kind == .sowing ? Sowing.ring(p.size) : StorehouseSowing.path(p.size)
                let store = path[0]
                // Sowing advances seeds toward the store even on a move that
                // deposits none. Count clockwise distance as a secondary,
                // visible goal metric, not as a tier or shortest-solve length.
                let remaining = (target[store] ?? 0) - (state[store] ?? 0)
                var distance = 0
                for i in 1..<path.count { distance += (state[path[i]] ?? 0) * (path.count-i) }
                return remaining * (path.count * Sowing.maxSeeds + 1) + distance
            case .waterJugs:
                let difference = (0..<WaterJugs.jugs).reduce(0) { $0 + abs((state[$1] ?? 0) - (target[$1] ?? 0)) }
                let unfinished = (0..<WaterJugs.jugs).filter { state[$0] != target[$0] }.count
                return difference * (WaterJugs.jugs + 1) + unfinished
            case .slidingTiles:
                var distance = 0, misplaced = 0
                for i in state.indices {
                    guard let tile = state[i], tile != 0 else { continue }
                    let home = tile-1
                    distance += abs(i/3-home/3) + abs(i%3-home%3)
                    if i != home { misplaced += 1 }
                }
                return distance * state.count + misplaced
            default: return Int.max
            }
        }
        // A proven direct strategy or prerequisite combination gives a
        // provisional upper-bound ordinary band. Horizon is a local planning
        // measure, not a contradiction depth or calibrated human percentile.
        // A sliding-tile displacement may need one worsening move followed
        // by two improving moves (Manhattan parity), so the elementary local
        // setup includes three steps for that specific rule. This is still
        // Solar, not a higher tier simply because it uses one more move.
        // Beyond local setup stays unclassified pending cross-family anchors.
        let horizons = p.kind == .slidingTiles ? [1, 3] : [1, 2]
        for horizon in horizons {
            var state = start, moves = 0
            work.decisions = 0; work.alternatives = 0
            while state != target && moves < movesAllowed {
                let prior = rank(state)
                var frontier: [(state: State, path: [Step])] = [(state, [])]
                var seen: Set<State> = [state]
                var chosen: [Step]? = nil
                var bestGain = 0, bestLength = 1, tied = false
                for level in 1...horizon where moves + level <= movesAllowed {
                    var next = [(state: State, path: [Step])]()
                    for node in frontier {
                        guard let steps = work.steps(p, node.state) else {
                            return Result(status: .outsideProofBudget, operations: limit-work.budget)
                        }
                        for step in steps where seen.insert(step.state).inserted {
                            next.append((step.state, node.path + [step]))
                        }
                    }
                    // If a visible local plan actually finishes, any route to
                    // the same target state is equivalent. Otherwise compare
                    // the rate of improvement in the public goal metric, not
                    // the hidden shortest route. A two/three-move plan can
                    // resolve poor or tied greedy choices. No arbitrary
                    // selection among equally promising *distinct* endpoints.
                    if let finish = next.first(where: { $0.state == target }) {
                        chosen = finish.path; tied = false; break
                    }
                    for endpoint in next {
                        let gain = prior - rank(endpoint.state)
                        guard gain > 0 else { continue }
                        let lhs = gain * bestLength, rhs = bestGain * level
                        if chosen == nil || lhs > rhs || (lhs == rhs && level < bestLength) {
                            bestGain = gain; bestLength = level; chosen = endpoint.path; tied = false
                        } else if lhs == rhs && level == bestLength {
                            tied = true
                        }
                    }
                    frontier = next
                    if frontier.isEmpty { break }
                }
                if tied { chosen = nil }
                guard let plan = chosen, let end = plan.last else { break }
                state = end.state; moves += plan.count
                if plan.count > 1 { work.decisions += 1 }
            }
            if state == target {
                return Result(status: .measured, band: work.decisions == 0 ? .beginner : .easy,
                              decisions: work.decisions, operations: limit-work.budget)
            }
        }
        return Result(status: .outsideProofBudget, operations: limit-work.budget)
    }

    /// Classic three-peg prerequisite decomposition applied to any starting
    /// arrangement. More discs only repeat the same strategy. Never classify
    /// a long optimal recursive plan as a higher logical tier.
    private static func hanoi(_ p: Puzzle, limit: Int, movesAllowed: Int) -> Result {
        let target = TowerOfHanoi.target(p)
        var state = p.startEntries, moves = 0, work = Work(budget: limit)
        var needsPrerequisite = false
        func place(_ disc: Int, at destination: Int) -> Bool {
            guard work.spend() else { return false }
            if disc < 0 { return true }
            guard let from = state[disc] else { return false }
            if from != destination {
                let auxiliary = 3 - from - destination
                if disc > 0 && (0..<disc).contains(where: { state[$0] != auxiliary }) {
                    needsPrerequisite = true
                    work.decisions += 1
                }
                guard place(disc-1, at: auxiliary), moves < movesAllowed,
                      let next = MoveRules.result(of: PuzzleMove(from: from, to: destination), in: p, entries: state)
                else { return false }
                state = next; moves += 1
            }
            return place(disc-1, at: destination)
        }
        guard place(p.size-1, at: target), state == p.solution.map(Optional.some) else {
            return Result(status: .outsideProofBudget, operations: limit-work.budget)
        }
        return Result(status: .measured, band: needsPrerequisite ? .easy : .beginner,
                      decisions: work.decisions, operations: limit-work.budget)
    }

    /// Public geometric resource proofs. Weight decreases with distance from
    /// the goal; a jump consumes two pegs to create one. We only admit a
    /// weighting after checking *every* possible jump cannot increase it.
    /// Therefore a position below the single target peg's weight is impossible.
    static func pegPotentials(_ p: Puzzle) -> [[Int]] {
        guard p.kind == .pegSolitaire, let target = p.solution.firstIndex(of: 1) else { return [] }
        let n = p.size, holes = PegSolitaire.holes(p)
        let lines = PegSolitaire.lines(n: n, holes: holes)
        var potentials = [[Int]]()
        for metric in 0...2 {
            let distances = p.solution.indices.map { i -> Int in
                let r = abs(i/n - target/n), c = abs(i%n - target%n)
                return metric == 0 ? r+c : (metric == 1 ? r : c)
            }
            let farthest = distances.max() ?? 0
            var weights = [Int](repeating: 1, count: farthest+2)
            if farthest > 0 {
                for d in stride(from: farthest-1, through: 0, by: -1) {
                    weights[d] = weights[d+1]+weights[d+2]
                }
            }
            let cells = distances.map { weights[$0] }
            if lines.allSatisfy({ cells[$0.to] <= cells[$0.from]+cells[$0.over] }) {
                potentials.append(cells)
            }
        }
        return potentials
    }

    /// A peg is removed on *every* jump, so peg count alone cannot identify a
    /// good move. Prove dead-end alternatives impossible, with bounded nesting.
    /// Never select an arbitrary promising jump when other options remain.
    private static func peg(_ p: Puzzle, limit: Int, target: State) -> Result {
        var work = Work(budget: limit)
        let weights = pegPotentials(p)
        let targetCell = p.solution.firstIndex(of: 1)!
        enum Viability { case impossible, unknown, exhausted }
        func proveDead(_ state: State, depth: Int, usePotential: Bool) -> Viability {
            if state == target { return .unknown }
            if usePotential {
                for weight in weights {
                    guard work.spend() else { return .exhausted }
                    let resource = state.indices.reduce(0) { $0 + (state[$1] == 1 ? weight[$1] : 0) }
                    if resource < weight[targetCell] { return .impossible }
                }
            }
            guard let steps = work.steps(p, state) else { return .exhausted }
            if steps.isEmpty { return .impossible }
            if depth == 0 { return .unknown }
            for step in steps {
                switch proveDead(step.state, depth: depth-1, usePotential: usePotential) {
                case .unknown: return .unknown
                case .exhausted: return .exhausted
                case .impossible: continue
                }
            }
            return .impossible
        }
        for level in 0...4 {
            var state = p.startEntries
            work.alternatives = 0; work.decisions = 0
            while state != target {
                guard let steps = work.steps(p, state) else { return Result(status: .outsideProofBudget, operations: limit-work.budget) }
                if let finish = steps.first(where: { $0.state == target }) { state = finish.state; break }
                if steps.count == 1 { state = steps[0].state; continue }
                if level == 0 { break }
                var surviving = [Step]()
                for step in steps {
                    switch proveDead(step.state, depth: level-1, usePotential: level >= 2) {
                    case .exhausted: return Result(status: .outsideProofBudget, operations: limit-work.budget)
                    case .unknown: surviving.append(step)
                    case .impossible: work.alternatives += 1
                    }
                }
                guard surviving.count == 1 else { break }
                work.decisions += 1
                state = surviving[0].state
            }
            if state == target {
                return Result(status: .measured, band: Difficulty.allCases[level], depth: max(0, level-1),
                              alternatives: work.alternatives, decisions: work.decisions, operations: limit-work.budget)
            }
        }
        return Result(status: .outsideProofBudget, operations: limit-work.budget)
    }
}
