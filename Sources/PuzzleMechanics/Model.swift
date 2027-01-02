import Foundation

/// Supported puzzle mechanics. Raw values are stable identifiers
/// shared with the Android port and persisted in save data; never rename them.
public enum PuzzleKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case sudoku
    case futoshiki
    case takuzu
    case nonogram
    case latinSquare
    case magicSquare
    case maze
    case pegSolitaire
    case shapeFit
    case sowing
    case queens
    case mapColouring
    case knightsTour
    case storehouseSowing
    case towerOfHanoi
    case waterJugs
    case skyscrapers
    case kropki
    case jigsawSudoku
    case sumCages
    case cageMath
    case lightUp
    case loneNumbers
    case slidingTiles
    case mineLogic

    public var id: String { rawValue }

    /// Kinds played by making moves (jumps, sowings) from a starting position rather than by
    /// filling in cells. Their hints point at the next move of a solution without making it, and
    /// *Check* steps back to the last position that can still be finished.
    public var isMoveBased: Bool {
        [.pegSolitaire, .sowing, .storehouseSowing, .towerOfHanoi, .waterJugs, .slidingTiles].contains(self)
    }
}

/// Five ordered mechanical difficulty bands. Raw values are stable because seeds,
/// save data and recipe catalogs use them.
public enum Difficulty: String, Codable, CaseIterable, Sendable, Identifiable, Comparable {
    /// Beginner: number grids use the easy puzzle with a third of its empty squares filled in;
    /// the others use the smallest board or the most spare moves (see
    /// `PuzzleGenerator.beginner(from:)`).
    case beginner
    case easy
    case medium
    case hard
    case expert

    public var id: String { rawValue }

    private var order: Int {
        switch self {
        case .beginner: 0
        case .easy: 1
        case .medium: 2
        case .hard: 3
        case .expert: 4
        }
    }

    public static func < (lhs: Difficulty, rhs: Difficulty) -> Bool { lhs.order < rhs.order }
}

/// A strict inequality between two orthogonally adjacent cells: `cells[less] < cells[greater]`.
public struct Inequality: Codable, Hashable, Sendable {
    public let less: Int
    public let greater: Int

    public init(less: Int, greater: Int) {
        self.less = less
        self.greater = greater
    }
}

/// Cells that must reach a target together: a sum cage or a cage-math cage.
public struct Cage: Codable, Hashable, Sendable {
    public enum Operation: String, Codable, Hashable, Sendable {
        case add, subtract, multiply, divide
    }

    public let cells: [Int]
    public let target: Int
    public let operation: Operation

    public init(cells: [Int], target: Int, operation: Operation) {
        self.cells = cells
        self.target = target
        self.operation = operation
    }
}

/// Explicit provenance for a future proof-calibrated generator. Nil on
/// every historical V1 puzzle; no V1 identity or persisted fields change.
public struct CalibratedPuzzleRecipe: Codable, Hashable, Sendable {
    public enum Source: String, Codable, Hashable, Sendable { case legacy, proceduralVariant, singularGuided }
    public let version: Int
    public let proofVersion: Int
    public let source: Source
    public let sourceDifficulty: Difficulty
    public let sourceSeed: UInt64

    init(source: Source, sourceDifficulty: Difficulty, sourceSeed: UInt64) {
        version = 2
        proofVersion = LogicalDifficultyCalibration.version
        self.source = source
        self.sourceDifficulty = sourceDifficulty
        self.sourceSeed = sourceSeed
    }
}

/// A fully specified, validated puzzle. Cells are stored row-major.
///
/// Value conventions per kind:
/// - sudoku / futoshiki / latinSquare: 1...size
/// - magicSquare: 1...size²
/// - takuzu: 0 (moon) or 1 (sun)
/// - nonogram: 0 (empty) or 1 (filled)
/// - maze: 1 (on the path) or 0; entries use nil for "not on the path"
/// - pegSolitaire: 1 (peg) or 0 (empty hole); the solution is the finish, one peg
/// - shapeFit: the piece number (1, 2, …) covering each cell, 0 outside the outline
/// - sowing: seeds in each pit; the solution is the finish, every seed in the store
/// - queens: 1 (queen) or 0 (no queen; a cross in entries); givens are queens only
/// - mapColouring: the colour 1...4 of the cell's region; givens colour whole regions
/// - knightsTour: 1...size², the order in which the knight lands on the square
/// - storehouseSowing: seeds in each pit and the storehouse; the solution has every seed stored
/// - towerOfHanoi: the peg (0…2) of each disc, smallest first; the solution has all on the target
/// - waterJugs: the water in each of three jugs; the solution is the target amounts
/// - skyscrapers, kropki, jigsawSudoku, sumCages, cageMath: 1...size (a Latin square)
public struct Puzzle: Codable, Hashable, Sendable, Identifiable {
    public let kind: PuzzleKind
    public let difficulty: Difficulty
    public let seed: UInt64
    public let size: Int
    /// Pre-filled cells; `nil` means the player must fill it.
    public let givens: [Int?]
    /// The unique solution.
    public let solution: [Int]
    /// Futoshiki only.
    public let inequalities: [Inequality]
    /// Nonogram only.
    public let rowClues: [[Int]]
    public let columnClues: [[Int]]
    /// Per-cell board data for kinds that need more than clues: a maze's open sides, peg
    /// solitaire's holes and starting pegs, sowing's starting seeds and move limit, a map's
    /// regions (see `Maze`, `PegSolitaire`, `Sowing` and `MapColouring`). Optional so saves from before it existed still load.
    public let layout: [Int]?
    /// Sum cages and cage math only. Optional so saves from before it existed still load.
    public let cages: [Cage]?
    /// Absent on V1. The displayed tier and source generation parameters
    /// are distinct for a proof-calibrated puzzle.
    public let calibratedRecipe: CalibratedPuzzleRecipe?

    public var id: String {
        let legacy = "\(kind.rawValue)-\(difficulty.rawValue)-\(seed)"
        if TinySudoku.matches(self) { return "tiny-" + legacy }
        return calibratedRecipe.map { ($0.source == .singularGuided ? "singular-v" : "v") + String($0.version) + "-" + legacy } ?? legacy
    }
    public var cellCount: Int { size * size }

    public init(
        kind: PuzzleKind,
        difficulty: Difficulty,
        seed: UInt64,
        size: Int,
        givens: [Int?],
        solution: [Int],
        inequalities: [Inequality] = [],
        rowClues: [[Int]] = [],
        columnClues: [[Int]] = [],
        layout: [Int]? = nil,
        cages: [Cage]? = nil,
        calibratedRecipe: CalibratedPuzzleRecipe? = nil
    ) {
        self.kind = kind
        self.difficulty = difficulty
        self.seed = seed
        self.size = size
        self.givens = givens
        self.solution = solution
        self.inequalities = inequalities
        self.rowClues = rowClues
        self.columnClues = columnClues
        self.layout = layout
        self.cages = cages
        self.calibratedRecipe = calibratedRecipe
    }

    /// The values a player can enter into a cell.
    public var symbols: [Int] {
        switch kind {
        case .sudoku, .futoshiki, .latinSquare, .skyscrapers, .kropki, .jigsawSudoku, .sumCages, .cageMath: Array(1...size)
        case .magicSquare, .knightsTour: Array(1...(size * size))
        case .takuzu, .nonogram, .queens, .lightUp, .loneNumbers, .mineLogic: [0, 1]
        case .maze: [1]
        case .pegSolitaire: [0, 1]
        case .shapeFit: Array(1...max(1, solution.max() ?? 1))
        case .sowing, .storehouseSowing, .towerOfHanoi, .waterJugs, .slidingTiles: []
        case .mapColouring: Array(1...MapColouring.colours)
        }
    }

    /// The board when play begins. For most kinds that's the givens; move-based kinds start
    /// from the position in their layout.
    public var startEntries: [Int?] {
        switch kind {
        case .pegSolitaire: PegSolitaire.startEntries(self)
        case .sowing: Sowing.startEntries(self)
        case .storehouseSowing: StorehouseSowing.startEntries(self)
        case .towerOfHanoi: TowerOfHanoi.startEntries(self)
        case .waterJugs: WaterJugs.startEntries(self)
        case .slidingTiles: SlidingTiles.startEntries(self)
        default: givens
        }
    }

    /// Shape fit only: each piece's squares, numbered from 1 in the order of this array.
    public var shapePieces: [[GridPoint]] {
        kind == .shapeFit ? ShapeFit.pieces(of: solution, n: size) : []
    }

    /// Move puzzles: the most moves allowed, if the kind uses a budget.
    public var moveLimit: Int? { MoveRules.moveLimit(of: self) }

    /// Map colouring only: the region number of each cell.
    public var regions: [Int] { kind == .mapColouring ? layout ?? [] : [] }

    /// Magic squares only: the total every row, column and long diagonal must reach.
    public var magicConstant: Int? {
        kind == .magicSquare ? MagicSquare.constant(size) : nil
    }
}
