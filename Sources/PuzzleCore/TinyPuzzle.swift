import PuzzleMechanics
import Foundation

/// Watch-sized boards. Separate from the phone difficulty ladder and pack seeds.
public enum TinyPuzzle: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case latin, binary, magic, queens
    case futoshiki, kropki, skyscrapers, nonogram, lightUp, loneNumbers
    case peg, sowing, storehouse, hanoi, jugs
    case cageMath, jigsawSudoku, sumCages, sudoku, map, maze, knight, shape
    /// The dormant canonical relay currently exposes entries only, not clue
    /// metadata. New local practice families may never enter that path until
    /// a matched presentation schema and device handoff are verified.
    public static let canonicalCases: [TinyPuzzle] = [.latin, .binary, .magic, .queens]
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .latin: "Latin Square"
        case .binary: "Binary Puzzle"
        case .magic: "Magic Square"
        // The n-queens problem on five squares. Never the bare word "Queens" (see the clearance doc).
        case .queens: "Five Queens"
        case .futoshiki, .kropki, .skyscrapers, .nonogram, .lightUp, .loneNumbers,
             .peg, .sowing, .storehouse, .hanoi, .jugs, .cageMath, .jigsawSudoku, .sumCages, .sudoku, .map, .maze, .knight, .shape: kind.displayName
        }
    }
    public var size: Int {
        switch self {
        case .latin, .magic, .futoshiki, .skyscrapers, .sowing, .hanoi, .jugs, .cageMath: 3
        case .binary, .kropki, .nonogram, .lightUp, .loneNumbers, .storehouse, .jigsawSudoku, .sumCages, .sudoku: 4
        case .queens, .peg, .map, .maze, .knight, .shape: 5
        }
    }
    public var instruction: String {
        switch self {
        case .latin: "1–3 once in each row and column"
        case .binary: "2 suns and 2 moons per row and column; each row and column is unique"
        case .magic: "1–9 once each; every row, column and diagonal adds up to 15"
        case .queens: "One queen in each row and column, and no two queens on a diagonal"
        case .futoshiki: "1–3 once per line; follow the inequality signs"
        case .kropki: "1–4 once per line. White: consecutive; black: double. No dot: neither. 1–2 white"
        case .skyscrapers: "1–3 once per line; edge clues count visible towers"
        case .nonogram: "Fill groups of squares matching the row and column clues"
        case .lightUp: "Light every open square; bulbs cannot see each other; numbered walls count bulbs"
        case .loneNumbers: "Shade repeats; shaded neighbours cannot touch, and the remaining cells stay connected"
        case .peg: "Jump over one peg into a hole; leave one peg on the ringed goal"
        case .sowing: "Sow clockwise; relay from occupied pits. Gather all seeds in the gold store"
        case .storehouse: "Sow from your row; capture across into the storehouse"
        case .hanoi: "Move top discs; never place a larger disc over a smaller one. Build the tower on the ringed peg"
        case .jugs: "Pour until a jug empties or fills. Reach each shown target"
        case .cageMath: "1–3 once per line; each outlined cage must match its target and operation"
        case .jigsawSudoku: "1–4 once in each row, column, and outlined irregular region"
        case .sumCages: "1–4 once per line and 2×2 box; each dashed cage adds to its total, with no repeats"
        case .sudoku: "1–4 once in every row, column and 2×2 box"
        case .map: "Fill each region with one of four colours. Neighbours sharing a border must differ"
        case .maze: "Swipe through open passages to the exit. Tap a drawn edge to remove it"
        case .knight: "Tap the next missing number's square. Every step is a chess knight's jump; given numbers are fixed"
        case .shape: "Choose a piece, rotate or flip it, and tap a top-left anchor to fit the whole piece into the outline"
        }
    }
    public var kind: PuzzleKind {
        switch self {
        case .latin: .latinSquare
        case .binary: .takuzu
        case .magic: .magicSquare
        case .queens: .queens
        case .futoshiki: .futoshiki
        case .kropki: .kropki
        case .skyscrapers: .skyscrapers
        case .nonogram: .nonogram
        case .lightUp: .lightUp
        case .loneNumbers: .loneNumbers
        case .peg: .pegSolitaire
        case .sowing: .sowing
        case .storehouse: .storehouseSowing
        case .hanoi: .towerOfHanoi
        case .jugs: .waterJugs
        case .cageMath: .cageMath
        case .jigsawSudoku: .jigsawSudoku
        case .sumCages: .sumCages
        case .sudoku: .sudoku
        case .map: .mapColouring
        case .maze: .maze
        case .knight: .knightsTour
        case .shape: .shapeFit
        }
    }

    /// What a tap cycles through and the Crown steps over, starting from empty.
    /// Queens put a queen first, then a cross (a note that a square holds none).
    public var symbols: [Int?] {
        switch self {
        case .latin, .futoshiki, .skyscrapers, .cageMath: [nil, 1, 2, 3]
        case .kropki, .jigsawSudoku, .sumCages, .sudoku, .map: [nil, 1, 2, 3, 4]
        case .binary, .nonogram, .lightUp, .loneNumbers: [nil, 1, 0]
        case .magic: [nil] + (1...9).map(Optional.some)
        case .queens: [nil, 1, 0]
        case .peg, .sowing, .storehouse, .hanoi, .jugs, .maze, .knight, .shape: [nil]
        }
    }

    /// How far along a game is, as the Watch shows it: queens placed for the queens board,
    /// filled squares otherwise.
    public func progress(_ session: GameSession) -> (done: Int, total: Int) {
        if self == .queens {
            return (session.entries.filter { $0 == 1 }.count, size)
        }
        if self == .shape {
            return (session.completedGroups.count, session.puzzle.shapePieces.count)
        }
        if self == .map {
            let regions = MapColouring.regionCells(session.puzzle.regions)
            return (regions.filter { cells in cells.allSatisfy { session.entries[$0] != nil } }.count, regions.count)
        }
        return (session.entries.compactMap { $0 }.count, session.puzzle.cellCount)
    }

    public func generate(seed: UInt64) -> Puzzle {
        switch self {
        case .magic:
            let puzzle = MagicSquare.generate(difficulty: .easy, seed: seed, size: size)
            precondition(PuzzleValidator.validate(puzzle).isValid)
            return puzzle
        case .queens:
            let puzzle = Queens.generate(difficulty: .easy, seed: seed, size: size)
            precondition(PuzzleValidator.validate(puzzle).isValid)
            return puzzle
        case .latin, .binary:
            return generateSmallGrid(seed: seed)
        case .sudoku:
            let puzzle = TinySudoku.generate(seed: seed)
            precondition(PuzzleValidator.validate(puzzle).isValid)
            return puzzle
        case .map:
            var candidate = seed
            var best: Puzzle?
            var bestOpen = -1
            for _ in 0..<64 {
                let puzzle = MapColouring.generate(difficulty: .beginner, seed: candidate)
                let open = MapColouring.regionCells(puzzle.regions).filter { region in
                    region.allSatisfy { puzzle.givens[$0] == nil }
                }.count
                if open > bestOpen { best = puzzle; bestOpen = open }
                if open >= 2 { break }
                candidate = Seeds.combine(candidate, 0x4D4150)
            }
            guard let best, bestOpen > 0, best.size == size, PuzzleValidator.validate(best).isValid else {
                preconditionFailure("A miniature map must have playable regions")
            }
            return best
        case .peg, .sowing, .storehouse, .hanoi, .jugs, .maze, .knight, .shape:
            let puzzle = PuzzleGenerator.generate(kind: kind, difficulty: .beginner, seed: seed)
            precondition(puzzle.size == size && PuzzleValidator.validate(puzzle).isValid)
            return puzzle
        case .futoshiki, .kropki, .skyscrapers, .nonogram, .lightUp, .loneNumbers, .cageMath, .jigsawSudoku, .sumCages:
            var candidateSeed = seed
            // A miniature puzzle still needs more than one genuine placement.
            // Derive new procedural candidates rather than keeping a trivial board.
            for attempt in 0..<64 {
                let puzzle: Puzzle
                switch self {
                case .futoshiki: puzzle = Futoshiki.generate(difficulty: .easy, seed: candidateSeed, size: size)
                case .kropki: puzzle = Kropki.generate(difficulty: .easy, seed: candidateSeed, size: size)
                case .skyscrapers: puzzle = Skyscrapers.generate(difficulty: .easy, seed: candidateSeed, size: size)
                case .nonogram: puzzle = Nonogram.generate(difficulty: .easy, seed: candidateSeed, size: size)
                case .lightUp: puzzle = LightUp.generate(difficulty: .easy, seed: candidateSeed, size: size)
                case .loneNumbers: puzzle = LoneNumbers.generate(difficulty: .easy, seed: candidateSeed, size: size)
                case .cageMath: puzzle = CageMath.generate(difficulty: .easy, seed: candidateSeed, size: size)
                case .jigsawSudoku: puzzle = JigsawSudoku.generate(difficulty: .easy, seed: candidateSeed, size: size)
                case .sumCages: puzzle = SumCages.generate(difficulty: .easy, seed: candidateSeed, size: size)
                default: preconditionFailure("Not a clue grid")
                }
                let byMark = [.nonogram, .lightUp, .loneNumbers].contains(self)
                let placements = puzzle.givens.indices.filter {
                    puzzle.givens[$0] == nil && (!byMark || puzzle.solution[$0] == 1)
                }.count
                if placements >= 2 || attempt == 63 {
                    precondition(placements > 0 && PuzzleValidator.validate(puzzle).isValid)
                    return puzzle
                }
                candidateSeed = Seeds.combine(candidateSeed, 0x54494E59)
            }
            preconditionFailure("Bounded Watch candidate loop must return")
        }
    }

    private func generateSmallGrid(seed: UInt64) -> Puzzle {
        var rng = SeededRandom(seed: seed)
        let n = size
        let solution = self == .latin
            ? Futoshiki.randomLatinSquare(n: n, rng: &rng)
            : Takuzu.randomSolution(n: n, rng: &rng)
        var givens = solution.map(Optional.some)
        let targetBlanks = self == .latin ? 5 : 9
        var blanks = 0
        func puzzle() -> Puzzle {
            Puzzle(kind: kind, difficulty: .easy, seed: seed, size: n,
                   givens: givens, solution: solution)
        }
        for index in rng.shuffled(Array(givens.indices)) {
            guard blanks < targetBlanks else { break }
            let original = givens[index]
            givens[index] = nil
            if PuzzleValidator.validate(puzzle()).isValid {
                blanks += 1
            } else {
                givens[index] = original
            }
        }
        let result = puzzle()
        precondition(blanks > 0 && PuzzleValidator.validate(result).isValid)
        return result
    }

    /// UI taps cycle visible symbols; no hidden answers or automatic completion.
    @discardableResult
    public func tap(_ index: Int, session: inout GameSession) -> Bool {
        guard !kind.isMoveBased, self != .maze, self != .shape, session.puzzle.kind == kind, session.puzzle.size == size,
              session.entries.indices.contains(index) else { return false }
        if self == .knight { return TinyKnightTour.place(cell: index, session: &session) }
        let current = session.entries[index]
        let position = symbols.firstIndex(of: current) ?? -1
        return setSymbol(symbols[(position + 1) % symbols.count], at: index, session: &session)
    }

    /// Crown and taps have identical real input semantics. A map edit affects
    /// the full region and is one Undo group, never a single square.
    @discardableResult
    public func setSymbol(_ value: Int?, at index: Int, session: inout GameSession) -> Bool {
        guard !kind.isMoveBased, self != .maze, self != .knight, self != .shape, session.puzzle.kind == kind, session.puzzle.size == size,
              session.entries.indices.contains(index), symbols.contains(value) else { return false }
        return self == .map ? session.setRegion(of: index, to: value) : session.set(index, to: value)
    }
}
