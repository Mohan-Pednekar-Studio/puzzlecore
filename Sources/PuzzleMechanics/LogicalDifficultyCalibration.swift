import Foundation

/// Versioned, *shadow-only* reasoning evidence. The requested generation tier,
/// duration, board size, solve length and reference score never select a band.
/// This is an engineering calibration model, not an empirical human rating.
public enum LogicalDifficultyCalibration {
    public static let version = 1

    public enum Status: String, Codable, Hashable, Sendable {
        case measured, notInstrumented, outsideProofBudget, invalidBoard
    }

    public struct Evidence: Codable, Hashable, Sendable {
        public let version: Int
        public let family: PuzzleKind
        public let status: Status
        /// Provisional band of the weakest adequate reference strategy; never
        /// a production eligibility decision. nil means there is no certificate.
        public let provisionalBand: Difficulty?
        /// Direct/combined deduction strategies have depth zero; contradiction
        /// nesting 1…3. Family-specific planning proofs report nil here.
        public let contradictionDepth: Int?
        /// Top-level alternative eliminations, not speculative search nodes.
        public let provedAlternatives: Int
        public let decisiveCells: Int
        /// Work is reported independently. It has no weight in the band.
        public let emptyCells: Int
        public let proofOperations: Int
    }

    /// Fixed operation limits make both success and failure reproducible across
    /// devices, independent of CPU timing. No insufficient proof is promoted.
    static let maxOperations = 60_000

    /// Shared constraint reasoning ladder. One locally refutable assumption
    /// differs from one whose contradiction itself needs interacting clues;
    /// two nested assumptions require a further logical dependency. Repeating
    /// any strategy arbitrarily many times does not change its band.
    struct Strategy: Sendable {
        let band: Difficulty
        let combined: Bool
        let trialCombined: Bool
        let depth: Int
    }
    static let strategies = [
        Strategy(band: .beginner, combined: false, trialCombined: false, depth: 0),
        Strategy(band: .easy, combined: true, trialCombined: false, depth: 0),
        Strategy(band: .medium, combined: true, trialCombined: false, depth: 1),
        Strategy(band: .hard, combined: true, trialCombined: true, depth: 1),
        Strategy(band: .expert, combined: true, trialCombined: true, depth: 2),
    ]

    public static func assess(_ puzzle: Puzzle) -> Evidence {
        assess(puzzle, operationLimit: maxOperations)
    }

    static func assess(_ p: Puzzle, operationLimit: Int) -> Evidence {
        let empties = p.givens.filter { $0 == nil }.count
        func result(_ status: Status, band: Difficulty? = nil, depth: Int? = nil,
                    trace: Trace = .init(), operations: Int = 0) -> Evidence {
            .init(version: version, family: p.kind, status: status, provisionalBand: band,
                  contradictionDepth: depth, provedAlternatives: trace.alternatives,
                  decisiveCells: trace.cells.count, emptyCells: empties, proofOperations: operations)
        }
        // Assess only supported, well-formed number domains. The remaining
        // families must get actual rule proof adapters, not fabricated caps.
        guard instrumentedFamilies.contains(p.kind) else { return result(.notInstrumented) }
        guard p.size > 0, p.size <= 16, p.givens.count == p.size * p.size,
              p.solution.count == p.givens.count,
              p.givens.indices.allSatisfy({ i in p.givens[i].map { $0 == p.solution[i] } ?? true }) else {
            return result(.invalidBoard)
        }
        if p.kind.isMoveBased {
            let proof = MoveDifficultyProof.assess(p, operationLimit: operationLimit)
            return .init(version: version, family: p.kind, status: proof.status,
                         provisionalBand: proof.band, contradictionDepth: proof.depth,
                         provedAlternatives: proof.alternatives, decisiveCells: proof.decisions,
                         emptyCells: empties, proofOperations: proof.operations)
        }
        if p.kind == .maze || p.kind == .shapeFit {
            let proof = SpatialDifficultyProof.assess(p, operationLimit: operationLimit)
            return .init(version: version, family: p.kind, status: proof.status,
                         provisionalBand: proof.band, contradictionDepth: proof.depth,
                         provedAlternatives: proof.alternatives, decisiveCells: proof.decisions,
                         emptyCells: empties, proofOperations: proof.operations)
        }
        guard let model = Model(p) else { return result(.invalidBoard) }
        // Validate the supplied completed board and givens independently of
        // its nominal tier. Do not invoke a generator's tier-specific logic
        // gate or unbounded search here: completing a sound deduction proof
        // itself establishes uniqueness. The reference grid is never an oracle.
        guard model.reference.allSatisfy({ (1...model.n).contains($0) }),
              model.start.allSatisfy({ (0...model.n).contains($0) }),
              model.check(model.reference) else { return result(.invalidBoard) }
        // Re-run each stronger solver from the original givens. A stronger
        // deduction never makes a board easier merely by being tried first.
        var budget = max(0, operationLimit)
        let initial = masks(n: model.n, grid: model.start)
        for strategy in strategies {
            var work = initial, trace = Trace()
            let outcome = solve(&work, model: model, combined: strategy.combined,
                                trialCombined: strategy.trialCombined, depth: strategy.depth,
                                budget: &budget, trace: &trace)
            let used = max(0, operationLimit) - budget
            switch outcome {
            case .solved:
                return result(.measured, band: strategy.band, depth: strategy.depth,
                              trace: trace, operations: used)
            case .contradiction: return result(.invalidBoard, operations: used)
            case .exhausted: return result(.outsideProofBudget, operations: used)
            case .stalled: continue
            }
        }
        return result(.outsideProofBudget, operations: max(0, operationLimit) - budget)
    }

    /// Internal qualification of an unregistered candidate using the identical
    /// common ladder and arithmetic deduction bounds as ordinary magic squares.
    static func assessPandiagonal(clues: [Int], solution: [Int], operationLimit: Int = maxOperations) -> Difficulty? {
        guard let model = Model(pandiagonalClues: clues, solution: solution) else { return nil }
        var budget = max(0, operationLimit)
        let initial = masks(n: model.n, grid: model.start)
        for strategy in strategies {
            var work = initial, trace = Trace()
            switch solve(&work, model: model, combined: strategy.combined,
                         trialCombined: strategy.trialCombined, depth: strategy.depth,
                         budget: &budget, trace: &trace) {
            case .solved: return strategy.band
            case .stalled: continue
            case .contradiction, .exhausted: return nil
            }
        }
        return nil
    }

    /// Exclusive shadow proof. Singular is deliberately not a Difficulty
    /// case. Every ordinary strategy must conclusively stall; an exhausted
    /// ordinary proof cannot be reinterpreted as harder reasoning.
    public enum SingularStatus: String, Codable, Hashable, Sendable {
        case certified, ordinaryAdequate, outsideProofBudget, unsupportedFamily, invalidBoard, insufficientEndurance
    }
    public struct SingularEvidence: Codable, Sendable {
        public let status: SingularStatus
        public let family: PuzzleKind
        public let ordinaryBand: Difficulty?
        public let depth: Int?
        public let provedAlternatives: Int
        public let decisiveCells: Int
        public let emptyCells: Int
        public let operations: Int
    }
    static func assessSingular(_ p: Puzzle, operationLimit: Int = 300_000) -> SingularEvidence {
        let empties = p.givens.filter { $0 == nil }.count
        var budget = max(0, operationLimit)
        func result(_ status: SingularStatus, band: Difficulty? = nil, depth: Int? = nil,
                    trace: Trace = .init()) -> SingularEvidence {
            .init(status: status, family: p.kind, ordinaryBand: band, depth: depth,
                  provedAlternatives: trace.alternatives, decisiveCells: trace.cells.count,
                  emptyCells: empties, operations: max(0, operationLimit)-budget)
        }
        guard instrumentedFamilies.contains(p.kind), !p.kind.isMoveBased,
              p.kind != .maze, p.kind != .shapeFit else { return result(.unsupportedFamily) }
        guard p.size > 0, p.size <= 16, p.givens.count == p.size*p.size,
              p.solution.count == p.givens.count,
              p.givens.indices.allSatisfy({ i in p.givens[i].map { $0 == p.solution[i] } ?? true }),
              let model = Model(p), model.reference.allSatisfy({ (1...model.n).contains($0) }),
              model.start.allSatisfy({ (0...model.n).contains($0) }), model.check(model.reference)
        else { return result(.invalidBoard) }
        let initial = masks(n: model.n, grid: model.start)
        for strategy in strategies {
            var state = initial, trace = Trace()
            let outcome = solve(&state, model: model, combined: strategy.combined,
                                trialCombined: strategy.trialCombined, depth: strategy.depth,
                                budget: &budget, trace: &trace)
            switch outcome {
            case .solved: return result(.ordinaryAdequate, band: strategy.band, depth: strategy.depth, trace: trace)
            case .contradiction: return result(.invalidBoard)
            case .exhausted: return result(.outsideProofBudget)
            case .stalled: continue
            }
        }
        // One deeper nested hypothesis than ordinary Cosmic, evaluated from
        // the original givens. Never accept a guessed branch or merely more moves.
        var deep = initial, trace = Trace()
        let outcome = solve(&deep, model: model, combined: true,
                            trialCombined: true, depth: 3, budget: &budget, trace: &trace)
        switch outcome {
        case .solved:
            // Endurance is a separate eligibility constraint. These
            // conservative shadow minima need independent anchor review.
            guard empties >= 20, trace.cells.count >= 3 else {
                return result(.insufficientEndurance, depth: 3, trace: trace)
            }
            return result(.certified, depth: 3, trace: trace)
        case .contradiction: return result(.invalidBoard)
        case .exhausted, .stalled: return result(.outsideProofBudget)
        }
    }

    /// Deliberately explicit; expanding the catalogue requires a sound adapter
    /// and procedural regression anchors for that family.
    public static let instrumentedFamilies: Set<PuzzleKind> = [
        .sudoku, .latinSquare, .futoshiki, .kropki, .jigsawSudoku, .skyscrapers, .sumCages, .cageMath,
        .queens, .mapColouring, .takuzu, .nonogram, .lightUp, .loneNumbers, .magicSquare, .knightsTour,
        .maze, .shapeFit, .pegSolitaire, .sowing, .storehouseSowing, .towerOfHanoi, .waterJugs, .slidingTiles, .mineLogic,
    ]

    private typealias Mask = UInt64
    private typealias Rule = (inout [Mask]) -> Bool
    private static func all(_ n: Int) -> Mask { (Mask(1) << (n + 1)) - 2 }
    private static func values(_ mask: Mask, n: Int) -> [Int] { (1...n).filter { mask & (Mask(1) << $0) != 0 } }
    private static func masks(n: Int, grid: [Int]) -> [Mask] { grid.map { $0 > 0 ? Mask(1) << $0 : all(n) } }
    private static func applyLatinRule(_ rule: LatinCSP.Rule, _ masks: inout [Mask]) -> Bool {
        // The existing grid rules operate on UInt16. Only small 1...9 domains
        // enter this adapter; larger path/magic domains use native UInt64 rules.
        guard masks.allSatisfy({ $0 <= UInt64(UInt16.max) }) else { return false }
        var small = masks.map { UInt16($0) }
        guard rule(&small) else { return false }
        masks = small.map { Mask($0) }
        return true
    }

    private enum Outcome: Equatable { case solved, contradiction, exhausted, stalled }
    private struct Trace {
        var alternatives = 0
        var cells: Set<Int> = []
    }

    private struct Model {
        let n: Int
        /// Domain variables, not necessarily board cells. Queens use columns
        /// by row and maps use one colour per region; binary domains map 0/1
        /// to mask values 1/2. Zero remains unknown in every start grid.
        let start: [Int]
        let reference: [Int]
        let units: [[Int]]
        let directRule: Rule
        let combinedRule: Rule
        let check: ([Int]) -> Bool

        init?(pandiagonalClues clues: [Int], solution: [Int]) {
            guard PandiagonalSquare.valid(solution), clues.count == 16,
                  zip(clues, solution).allSatisfy({ $0 == 0 || $0 == $1 }) else { return nil }
            n = 16; start = clues; reference = solution; units = [Array(0..<16)]
            directRule = Self.magicRule(lines: PandiagonalSquare.lines, target: 34, symbols: 16, unresolvedLimit: 1)
            combinedRule = Self.magicRule(lines: PandiagonalSquare.lines, target: 34, symbols: 16, unresolvedLimit: 3)
            check = PandiagonalSquare.valid
        }

        init?(_ p: Puzzle) {
            let size = p.size
            let noRule: Rule = { _ in true }
            if p.kind == .magicSquare {
                guard (3...5).contains(size), MagicSquare.isValidSolution(n: size, p.solution) else { return nil }
                n = size*size; units = [Array(0..<(size*size))]
                start = p.givens.map { $0 ?? 0 }; reference = p.solution
                directRule = Self.magicRule(size: size, unresolvedLimit: 1)
                combinedRule = Self.magicRule(size: size, unresolvedLimit: 3)
                check = { MagicSquare.isValidSolution(n: size, $0) }
                return
            }
            if p.kind == .knightsTour {
                guard (5...6).contains(size), KnightsTour.isValidSolution(n: size, p.solution) else { return nil }
                let count = size*size
                n = count; units = [Array(0..<count)]
                // Variables are numbered moves; each domain holds possible
                // positions, not Arabic digits incorrectly treated as a row.
                start = (1...count).map { step in p.givens.firstIndex(of: step).map { $0+1 } ?? 0 }
                reference = (1...count).map { step in p.solution.firstIndex(of: step).map { $0+1 } ?? 0 }
                let pairs = (0..<(count-1)).map { ($0,$0+1) }
                let accepts: (Int,Int,Int) -> Bool = { _,x,y in KnightsTour.isKnightMove(x-1,y-1,n:size) }
                directRule = Self.pairs(n: count, pairs: pairs, direct: true, accepts: accepts)
                combinedRule = Self.pairs(n: count, pairs: pairs, direct: false, accepts: accepts)
                check = { positions in
                    guard positions.count == count, Set(positions).count == count,
                          positions.allSatisfy({ (1...count).contains($0) }) else { return false }
                    var board = [Int](repeating: 0, count: count)
                    for (step,pos) in positions.enumerated() { board[pos-1] = step+1 }
                    return KnightsTour.isValidSolution(n: size, board)
                }
                return
            }
            if p.kind == .queens {
                guard size <= 12, Queens.isValidSolution(n: size, p.solution),
                      p.givens.allSatisfy({ $0 == nil || $0 == 1 }) else { return nil }
                n = size
                // A valid queen solution has exactly one queen in each row.
                start = (0..<size).map { row in
                    (0..<size).first(where: { p.givens[row * size + $0] == 1 }).map { $0 + 1 } ?? 0
                }
                reference = (0..<size).map { row in
                    (0..<size).first(where: { p.solution[row * size + $0] == 1 }).map { $0 + 1 } ?? 0
                }
                units = [Array(0..<size)] // columns must be a permutation
                let pairs = (0..<size).flatMap { a in ((a+1)..<size).map { (a,$0) } }
                let accepts: (Int,Int,Int) -> Bool = { i,x,y in x != y && abs(x-y) != abs(pairs[i].0-pairs[i].1) }
                directRule = Self.pairs(n: size, pairs: pairs, direct: true, accepts: accepts)
                combinedRule = Self.pairs(n: size, pairs: pairs, direct: false, accepts: accepts)
                check = { columns in
                    columns.count == size && columns.indices.allSatisfy { a in
                        ((a+1)..<size).allSatisfy { b in columns[a] != columns[b] && abs(columns[a]-columns[b]) != abs(a-b) }
                    }
                }
                return
            }
            if p.kind == .mapColouring {
                guard let layout = p.layout, layout.count == size*size,
                      layout.allSatisfy({ (0..<(size*size)).contains($0) }),
                      MapColouring.isValidSolution(n: size, p.solution, layout: layout),
                      MapColouring.givensColourWholeRegions(p) else { return nil }
                n = MapColouring.colours
                start = MapColouring.regionColours(p.givens.map { $0 ?? 0 }, layout: layout)
                reference = MapColouring.regionColours(p.solution, layout: layout)
                units = [] // adjacent regions differ; not all regions have distinct colours
                let graph = MapColouring.borders(n: size, layout: layout)
                let edges = graph.indices.flatMap { a in graph[a].sorted().filter { a < $0 }.map { (a,$0) } }
                directRule = Self.pairs(n: MapColouring.colours, pairs: edges, direct: true, accepts: { _,x,y in x != y })
                let adjacent = Self.pairs(n: MapColouring.colours, pairs: edges, direct: false, accepts: { _,x,y in x != y })
                let triangles: [(Int, Int, Int)] = edges.flatMap { edge in
                    graph[edge.0].intersection(graph[edge.1]).sorted().map { (edge.0, edge.1, $0) }
                }
                combinedRule = { masks in
                    guard adjacent(&masks) else { return false }
                    // Adjacent regions restricted to the same two colours
                    // must use both of them. Their common neighbour can use
                    // neither. This is a genuine interacting constraint.
                    for (a,b,c) in triangles where masks[a] == masks[b] && masks[a].nonzeroBitCount == 2 {
                        masks[c] &= ~masks[a]
                        if masks[c] == 0 { return false }
                    }
                    return true
                }
                check = { colours in colours.count == graph.count && edges.allSatisfy { colours[$0.0] != colours[$0.1] } }
                return
            }
            if [.takuzu, .nonogram, .lightUp, .loneNumbers, .mineLogic].contains(p.kind) {
                guard p.givens.allSatisfy({ $0 == nil || $0 == 0 || $0 == 1 }),
                      p.solution.allSatisfy({ $0 == 0 || $0 == 1 }) else { return nil }
                n = 2; units = []
                start = p.givens.map { $0.map { $0 + 1 } ?? 0 }
                reference = p.solution.map { $0 + 1 }
                switch p.kind {
                case .takuzu:
                    guard size >= 4 && size.isMultiple(of: 2) else { return nil }
                    directRule = Self.binaryRule { Takuzu.propagate(&$0, n: size, lines: Takuzu.lines(size)) }
                    combinedRule = Self.binaryRule { grid in
                        guard Takuzu.propagate(&grid, n: size, lines: Takuzu.lines(size)) else { return false }
                        return Self.takuzuLineCheck(&grid, size: size)
                    }
                    check = { Takuzu.isValidSolution(n: size, $0.map { $0 - 1 }) }
                case .nonogram:
                    guard size <= 12, p.rowClues.count == size, p.columnClues.count == size,
                          (p.rowClues + p.columnClues).allSatisfy({ line in line.allSatisfy { (1...size).contains($0) } && line.reduce(0,+) + max(0,line.count-1) <= size }) else { return nil }
                    directRule = Self.binaryRule { Self.nonogramLines(&$0, size: size, clues: p.rowClues + p.columnClues, combined: false) }
                    combinedRule = Self.binaryRule { Self.nonogramLines(&$0, size: size, clues: p.rowClues + p.columnClues, combined: true) }
                    check = { Nonogram.isValidSolution(n: size, $0.map { $0 - 1 }, rows: p.rowClues, cols: p.columnClues) }
                case .lightUp:
                    guard let layout = p.layout, layout.count == size*size,
                          layout.allSatisfy({ (-2...4).contains($0) }),
                          p.givens.indices.allSatisfy({ (layout[$0] != LightUp.white) ? p.givens[$0] == 0 : true }) else { return nil }
                    let board = LightUp.Board(n: size, layout: layout)
                    directRule = Self.binaryRule { grid in
                        switch LightUp.next(board, grid) {
                        case .contradiction?: return false
                        case .deduce(let d)?:
                            if case .onlyLight = d.reason { return true } // intersecting sightlines
                            grid[d.cell] = d.bulb ? 1 : 0; return true
                        case nil: return true
                        }
                    }
                    combinedRule = Self.binaryRule { LightUp.propagate(board, &$0) }
                    check = { LightUp.isValidSolution(n: size, $0.map { $0 - 1 }, layout: layout) }
                case .mineLogic:
                    guard let layout = p.layout, layout.count == size*size,
                          layout.allSatisfy({ (-1...8).contains($0) }),
                          p.givens.indices.allSatisfy({ (layout[$0] != MineLogic.open) ? p.givens[$0] == 0 : true }) else { return nil }
                    let board = MineLogic.Board(n: size, layout: layout)
                    directRule = Self.binaryRule { grid in
                        switch MineLogic.next(board, grid, pairs: false) {
                        case .contradiction?: return false
                        case .deduce(let d)?: grid[d.cell] = d.mine ? 1 : 0; return true
                        case nil: return true
                        }
                    }
                    combinedRule = Self.binaryRule { MineLogic.propagate(board, &$0) }
                    check = { MineLogic.isValidSolution(n: size, $0.map { $0 - 1 }, layout: layout) }
                case .loneNumbers:
                    guard let numbers = p.layout, numbers.count == size*size, size >= 3 else { return nil }
                    directRule = Self.binaryRule { Self.loneStep(&$0, size: size, numbers: numbers, combined: false) }
                    combinedRule = Self.binaryRule { Self.loneStep(&$0, size: size, numbers: numbers, combined: true) }
                    check = { LoneNumbers.isValidSolution(n: size, $0.map { $0 - 1 }, numbers: numbers) }
                default: return nil
                }
                return
            }
            let n = size
            guard n <= 9, p.givens.allSatisfy({ $0.map { (1...n).contains($0) } ?? true }) else { return nil }
            self.n = n
            start = p.givens.map { $0 ?? 0 }; reference = p.solution
            switch p.kind {
            case .sudoku:
                guard n == 9 else { return nil }
                units = Sudoku.units
                directRule = noRule; combinedRule = noRule
                check = Sudoku.isValidSolution
            case .latinSquare:
                units = LatinCSP.lines(n)
                directRule = noRule; combinedRule = noRule
                check = { LatinCSP.isLatin(n: n, $0) }
            case .futoshiki:
                guard p.inequalities.allSatisfy({ (0..<(n*n)).contains($0.less) && (0..<(n*n)).contains($0.greater) }) else { return nil }
                units = LatinCSP.lines(n)
                let pairs = p.inequalities.map { ($0.less, $0.greater) }
                directRule = Self.pairs(n: n, pairs: pairs, direct: true, accepts: { _, x, y in x < y })
                combinedRule = Self.pairs(n: n, pairs: pairs, direct: false, accepts: { _, x, y in x < y })
                check = { Futoshiki.isValidSolution(n: n, $0, inequalities: p.inequalities) }
            case .kropki:
                guard let layout = p.layout, layout.count == n*n else { return nil }
                units = LatinCSP.lines(n)
                let edges = Kropki.pairs(n: n, layout: layout)
                let pairs = edges.map { ($0.a, $0.b) }
                directRule = Self.pairs(n: n, pairs: pairs, direct: true, accepts: { i, x, y in x != y && Kropki.dot(x, y) == edges[i].dot })
                combinedRule = Self.pairs(n: n, pairs: pairs, direct: false, accepts: { i, x, y in x != y && Kropki.dot(x, y) == edges[i].dot })
                check = { Kropki.isValidSolution(n: n, $0, layout: layout) }
            case .jigsawSudoku:
                guard let layout = p.layout, layout.count == n*n, Regions.isJigsaw(n: n, layout: layout) else { return nil }
                units = JigsawSudoku.units(n: n, layout: layout)
                directRule = noRule; combinedRule = noRule
                check = { JigsawSudoku.isValidSolution(n: n, $0, layout: layout) }
            case .skyscrapers:
                guard p.rowClues.count == n, p.columnClues.count == n,
                      (p.rowClues + p.columnClues).allSatisfy({ $0.count == 2 && $0.allSatisfy { (0...n).contains($0) } }) else { return nil }
                units = LatinCSP.lines(n)
                directRule = Self.towerRule(n: n, rows: p.rowClues, cols: p.columnClues, unresolvedLimit: 1)
                combinedRule = Self.towerRule(n: n, rows: p.rowClues, cols: p.columnClues, unresolvedLimit: 3)
                check = { Skyscrapers.isValidSolution(n: n, $0, rows: p.rowClues, cols: p.columnClues) }
            case .sumCages, .cageMath:
                let distinct = p.kind == .sumCages
                // The procedural generator may merge a leftover singleton
                // into a five-cell Cosmic Sum Cage. This is a valid six-cell
                // cage; the proof limits *unresolved* cells, not total size.
                // Distinct cages can contain up to n values. Cage Math's
                // generated cages have at most four cells.
                guard let cages = p.cages, SumCages.coversGrid(n: n, cages: cages),
                      cages.allSatisfy({ !$0.cells.isEmpty && $0.cells.count <= (distinct ? n : 9) && $0.target > 0 }) else { return nil }
                if distinct && n != 6 && n != 9 { return nil }
                units = distinct ? SumCages.units(n) : LatinCSP.lines(n)
                directRule = Self.cageRule(n: n, cages: cages, distinct: distinct, unresolvedLimit: 1)
                combinedRule = Self.cageRule(n: n, cages: cages, distinct: distinct, unresolvedLimit: 3)
                if distinct { check = { SumCages.isValidSolution(n: n, $0, cages: cages) } }
                else { check = { CageMath.isValidSolution(n: n, $0, cages: cages) } }
            default: return nil
            }
        }

        static func magicRule(size: Int, unresolvedLimit: Int) -> Rule {
            magicRule(lines: MagicSquare.lines(size), target: MagicSquare.constant(size), symbols: size*size, unresolvedLimit: unresolvedLimit)
        }

        static func magicRule(lines: [[Int]], target: Int, symbols: Int, unresolvedLimit: Int) -> Rule {
            { masks in
                for line in lines {
                    let open = line.filter { masks[$0].nonzeroBitCount > 1 }
                    let fixed = line.filter { masks[$0].nonzeroBitCount == 1 }.map { masks[$0].trailingZeroBitCount }
                    let remainder = target - fixed.reduce(0,+)
                    if open.isEmpty { if remainder != 0 { return false }; continue }
                    guard remainder > 0 else { return false }
                    guard open.count <= unresolvedLimit else { continue }
                    var support = [Mask](repeating: 0, count: open.count)
                    var chosen = [Int](repeating: 0, count: open.count)
                    func enumerate(_ i: Int, _ sum: Int, _ used: Mask) {
                        if i == open.count {
                            if sum == remainder { for (k,v) in chosen.enumerated() { support[k] |= Mask(1) << v } }
                            return
                        }
                        for v in LogicalDifficultyCalibration.values(masks[open[i]] & ~used, n: symbols) where sum+v <= remainder {
                            chosen[i] = v
                            enumerate(i+1, sum+v, used | (Mask(1) << v))
                        }
                    }
                    enumerate(0, 0, fixed.reduce(Mask(0)) { $0 | (Mask(1) << $1) })
                    for (i,cell) in open.enumerated() {
                        masks[cell] &= support[i]
                        if masks[cell] == 0 { return false }
                    }
                }
                return true
            }
        }

        /// Elementary clue extremes, then only small (one or three unknown)
        /// line intersections. Enumerating an unrestricted 7! permutation set
        /// is not silently called Solar; the model stalls unless adequate.
        static func towerRule(n: Int, rows: [[Int]], cols: [[Int]], unresolvedLimit: Int) -> Rule {
            { masks in
                let lines = LatinCSP.lines(n)
                let clues = rows + cols
                var limited = clues
                for (index, line) in lines.enumerated() {
                    for (cells, clue) in [(line, clues[index][0]), (Array(line.reversed()), clues[index][1])] {
                        if clue > 0 {
                            // At position i, a height h can leave at most
                            // n-h visible taller towers later, and at most
                            // i+1 towers before/including itself. So
                            // h <= n+i+1-clue. This elementary visibility
                            // bound prevents inflating a straightforward
                            // edge-clue deduction into hypothetical logic.
                            for (i,cell) in cells.enumerated() {
                                let ceiling = min(n, n+i+1-clue)
                                masks[cell] &= LogicalDifficultyCalibration.all(ceiling)
                            }
                        }
                        if clue == 1 { masks[cells[0]] &= Mask(1) << n }
                        if clue == n {
                            for (i, cell) in cells.enumerated() { masks[cell] &= Mask(1) << (i + 1) }
                        }
                    }
                    let open = line.filter { masks[$0].nonzeroBitCount > 1 }
                    var combinations = 1
                    for cell in open { combinations = min(82, combinations*masks[cell].nonzeroBitCount) }
                    // A line with several nearly forced cells can still have
                    // a small support table. Do not force a higher band just
                    // because there happen to be four instead of three blanks.
                    if open.count > unresolvedLimit && !(unresolvedLimit > 1 && combinations <= 81) {
                        limited[index] = [0, 0]
                    }
                }
                guard !masks.contains(0) else { return false }
                let rule = Skyscrapers.rule(n: n, rows: Array(limited.prefix(n)), cols: Array(limited.suffix(n)))
                return LogicalDifficultyCalibration.applyLatinRule(rule, &masks)
            }
        }

        /// A one-unknown arithmetic relation is direct. Combining up to three
        /// unresolved cells is bounded clue work, not unrestricted cage search.
        static func cageRule(n: Int, cages: [Cage], distinct: Bool, unresolvedLimit: Int) -> Rule {
            { masks in
                let inspect = cages.filter { cage in
                    cage.cells.filter { masks[$0].nonzeroBitCount > 1 }.count <= unresolvedLimit
                }
                return LogicalDifficultyCalibration.applyLatinRule(Regions.cageRule(n: n, cages: inspect, distinct: distinct), &masks)
            }
        }

        /// Convert actual binary puzzle values to and from finite domains. No
        /// undecided value is treated as a solution; each returned bit is intersected.
        static func binaryRule(_ rule: @escaping (inout [Int]) -> Bool) -> Rule {
            { masks in
                guard !masks.contains(0) else { return false }
                var grid = masks.map { $0.nonzeroBitCount == 1 ? $0.trailingZeroBitCount - 1 : -1 }
                guard rule(&grid) else { return false }
                for i in masks.indices where grid[i] != -1 { masks[i] &= Mask(1) << (grid[i] + 1) }
                return !masks.contains(0)
            }
        }

        static func loneStep(_ grid: inout [Int], size: Int, numbers: [Int], combined: Bool) -> Bool {
            switch LoneNumbers.next(n: size, numbers: numbers, grid) {
            case .contradiction?: return false
            case .deduce(let d)?:
                switch d.reason {
                case .besideShaded, .keptTwin: break
                case .pairInLine, .sandwich, .keepsJoined: if !combined { return true }
                default: return true // deeper hypothetical trial is separately certified
                }
                grid[d.cell] = d.shaded ? 1 : 0; return true
            case nil: return true
            }
        }

        /// An incomplete binary line can use the other completed lines as
        /// constraints. Only enumerate at most three remaining unknown cells.
        static func takuzuLineCheck(_ grid: inout [Int], size: Int) -> Bool {
            for lines in [Array(Takuzu.lines(size).prefix(size)), Array(Takuzu.lines(size).suffix(size))] {
                for line in lines {
                    let values = line.map { grid[$0] }, open = values.indices.filter { values[$0] == -1 }
                    guard !open.isEmpty && open.count <= 3 else { continue }
                    let other = Set(lines.filter { $0 != line }.map { $0.map { grid[$0] } }.filter { !$0.contains(-1) })
                    var supports = [Int](repeating: 0, count: open.count)
                    for mask in 0..<(1 << open.count) {
                        var candidate = values
                        for (i,index) in open.enumerated() { candidate[index] = (mask >> i) & 1 }
                        let ones = candidate.filter { $0 == 1 }.count
                        var hasTriple = false
                        for i in 0..<(size - 2) {
                            let value = candidate[i]
                            if value == candidate[i + 1] && value == candidate[i + 2] { hasTriple = true; break }
                        }
                        guard ones == size / 2, !hasTriple, !other.contains(candidate) else { continue }
                        for (i,index) in open.enumerated() { supports[i] |= 1 << candidate[index] }
                    }
                    if supports.contains(0) { return false }
                    for (i,index) in open.enumerated() where supports[i].nonzeroBitCount == 1 {
                        grid[line[index]] = supports[i].trailingZeroBitCount
                    }
                }
            }
            return true
        }

        /// Direct overlap is clue-local even on a longer line. Combined uses
        /// the existing line-intersection proof only for a small unresolved area.
        static func nonogramLines(_ grid: inout [Int], size: Int, clues: [[Int]], combined: Bool) -> Bool {
            for (index, line) in LatinCSP.lines(size).enumerated() {
                let clue = clues[index], total = clue.reduce(0,+)
                let current = line.map { grid[$0] }
                let fixedFilled = current.filter { $0 == 1 }.count
                let fixedEmpty = current.filter { $0 == 0 }.count
                if fixedFilled > total || fixedEmpty > size-total { return false }
                if fixedFilled == total || fixedEmpty == size-total {
                    let fill = fixedFilled == total ? 0 : 1
                    for cell in line where grid[cell] == -1 { grid[cell] = fill }
                }
                let span = total + max(0, clue.count-1), slack = size-span
                var offset = 0
                for run in clue {
                    let latest = offset+slack, earliestEnd = offset+run
                    if latest < earliestEnd {
                        for spot in latest..<earliestEnd {
                            let cell = line[spot]
                            if grid[cell] == 0 { return false }
                            grid[cell] = 1
                        }
                    }
                    offset += run+1
                }
                let now = line.map { grid[$0] }
                if combined && now.filter({ $0 == -1 }).count <= 5 {
                    guard let forced = Nonogram.solveLine(clue, now) else { return false }
                    for (i,cell) in line.enumerated() where forced[i] != -1 { grid[cell] = forced[i] }
                } else if !now.contains(-1) && Nonogram.clue(for: now) != clue { return false }
            }
            return true
        }

        /// Direct: read an assigned neighbor (or the clue's own impossible
        /// extremes on initially unrestricted domains). Combined: intersect
        /// two partially constrained domains. Both only remove candidates with
        /// no supporting value, so no hidden solution is consulted.
        static func pairs(n: Int, pairs: [(Int, Int)], direct: Bool,
                          accepts: @escaping (Int, Int, Int) -> Bool) -> Rule {
            let support = pairs.indices.map { index in
                (1...n).map { x in (1...n).reduce(Mask(0)) { value, y in
                    accepts(index,x,y) ? value | (Mask(1) << y) : value
                }}
            }
            return { masks in
                for (index, pair) in pairs.enumerated() {
                    let (a,b) = pair
                    let xMask = direct && masks[a].nonzeroBitCount > 1 && masks[b].nonzeroBitCount > 1 ? LogicalDifficultyCalibration.all(n) : masks[a]
                    let yMask = direct && masks[a].nonzeroBitCount > 1 && masks[b].nonzeroBitCount > 1 ? LogicalDifficultyCalibration.all(n) : masks[b]
                    var keepA: Mask = 0, keepB: Mask = 0
                    for x in LogicalDifficultyCalibration.values(xMask, n: n) {
                        let ys = support[index][x-1] & yMask
                        if ys != 0 { keepA |= Mask(1) << x; keepB |= ys }
                    }
                    masks[a] &= keepA; masks[b] &= keepB
                    if masks[a] == 0 || masks[b] == 0 { return false }
                }
                return true
            }
        }
    }

    /// Candidate pairs/triples in an all-different unit give an elementary
    /// combined deduction: exactly k possible symbols in k cells reserve
    /// those symbols. This is not a guessed branch. Limit to ordinary
    /// small-domain boards; large permutation boards have their own anchors.
    private static func smallHallSets(_ work: inout [Mask], unit: [Int]) -> Bool {
        let eligible = unit.filter { (2...3).contains(work[$0].nonzeroBitCount) }
        func reserve(_ cells: [Int], _ symbols: Mask, work: inout [Mask]) -> Bool {
            let set = Set(cells)
            for i in unit where !set.contains(i) {
                work[i] &= ~symbols
                if work[i] == 0 { return false }
            }
            return true
        }
        for (i,a) in eligible.enumerated() {
            for (j,b) in eligible.enumerated() where j > i {
                let pair = work[a] | work[b]
                if pair.nonzeroBitCount == 2 {
                    if !reserve([a,b], pair, work: &work) { return false }
                }
                for c in eligible.dropFirst(j+1) {
                    // Earlier pair elimination can leave a singleton; don't
                    // count the same already-forced cell as a new clue.
                    if work[a].nonzeroBitCount < 2 || work[b].nonzeroBitCount < 2 || work[c].nonzeroBitCount < 2 { continue }
                    let symbols = work[a] | work[b] | work[c]
                    if symbols.nonzeroBitCount == 3 && !reserve([a,b,c], symbols, work: &work) { return false }
                }
            }
        }
        return true
    }

    /// If every possible location of a symbol in an all-different unit lies
    /// in another unit, the latter cannot put that symbol elsewhere. Classic
    /// row/box and region/line interactions, independent of board size.
    private static func intersectUnits(_ work: inout [Mask], model: Model) -> Bool {
        let sets = model.units.map { Set($0) }
        for (i,unit) in model.units.enumerated() {
            for j in model.units.indices where j != i {
                let overlap = sets[i].intersection(sets[j])
                if overlap.count <= 1 { continue }
                let apart = unit.filter { !overlap.contains($0) }
                let other = model.units[j].filter { !overlap.contains($0) }
                if apart.isEmpty || other.isEmpty { continue }
                let outsideSymbols = apart.reduce(Mask(0)) { $0 | work[$1] }
                let insideSymbols = overlap.reduce(Mask(0)) { $0 | work[$1] }
                let reserved = insideSymbols & ~outsideSymbols
                if reserved == 0 { continue }
                for cell in other {
                    work[cell] &= ~reserved
                    if work[cell] == 0 { return false }
                }
            }
        }
        return true
    }

    /// Fixed-point direct deductions, then optional hidden singles and
    /// constraint intersections. Repeat applications are not a higher tier.
    private static func propagate(_ work: inout [Mask], model: Model, combined: Bool,
                                  budget: inout Int) -> Outcome {
        while true {
            guard budget > 0 else { return .exhausted }; budget -= 1
            let before = work
            for unit in model.units {
                var fixed: Mask = 0
                for i in unit where work[i].nonzeroBitCount == 1 {
                    if fixed & work[i] != 0 { return .contradiction }
                    fixed |= work[i]
                }
                for i in unit where work[i].nonzeroBitCount != 1 { work[i] &= ~fixed }
                if work.contains(0) { return .contradiction }
                if combined {
                    for value in 1...model.n {
                        let bit = Mask(1) << value
                        let cells = unit.filter { work[$0] & bit != 0 }
                        if cells.isEmpty { return .contradiction }
                        if cells.count == 1 { work[cells[0]] = bit }
                    }
                    if model.n <= 9 && !smallHallSets(&work, unit: unit) { return .contradiction }
                }
            }
            if combined && model.n <= 9 && !intersectUnits(&work, model: model) { return .contradiction }
            guard (combined ? model.combinedRule(&work) : model.directRule(&work)), !work.contains(0) else { return .contradiction }
            if work.allSatisfy({ $0.nonzeroBitCount == 1 }) {
                return model.check(work.map { $0.trailingZeroBitCount }) ? .solved : .contradiction
            }
            if work == before { return .stalled }
        }
    }

    /// A failed candidate is eliminated only by a complete contradiction
    /// proof using a weaker solver. A viable completion or stalled branch is
    /// never accepted as an answer, never commits a guess, and never scores as
    /// higher difficulty. Repeated alternative probes consume budget only.
    private static func solve(_ work: inout [Mask], model: Model, combined: Bool,
                              trialCombined: Bool, depth: Int, budget: inout Int, trace: inout Trace) -> Outcome {
        while true {
            let outcome = propagate(&work, model: model, combined: combined, budget: &budget)
            if outcome != .stalled || depth == 0 { return outcome }
            let order = work.indices.filter { work[$0].nonzeroBitCount > 1 }
                .sorted { (work[$0].nonzeroBitCount, $0) < (work[$1].nonzeroBitCount, $1) }
            var eliminated = false
            outer: for cell in order {
                for value in values(work[cell], n: model.n) {
                    var branch = work, shadow = Trace()
                    let bit = Mask(1) << value
                    branch[cell] = bit
                    let verdict = solve(&branch, model: model, combined: trialCombined,
                                        trialCombined: trialCombined, depth: depth - 1,
                                        budget: &budget, trace: &shadow)
                    if verdict == .exhausted { return .exhausted }
                    if verdict == .contradiction {
                        work[cell] &= ~bit
                        trace.alternatives += 1; trace.cells.insert(cell)
                        eliminated = true
                        break outer
                    }
                }
            }
            if !eliminated { return .stalled }
        }
    }
}
