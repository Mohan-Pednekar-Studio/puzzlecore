import Foundation

/// Independent input-only neutral practice JSON contract for additional
/// mechanically backed families. Existing PracticeWire v1 and both C/JNI
/// entry points remain untouched. No provider, product save, reward, account,
/// authoritative competition or caller-supplied solution enters this API.
public enum PracticeWireV2 {
    public static let schemaVersion = 2
    public static let maximumRequestBytes = 4096
    private static let sumCagesMemo = AcceptedNumericPuzzleMemo(capacity: 8)
    private static let cageMathMemo = AcceptedNumericPuzzleMemo(capacity: 8)
    private static let markGridMemo = AcceptedNumericPuzzleMemo(capacity: 8)
    private static let numericMemo = AcceptedNumericPuzzleMemo(capacity: 8)
    private static let spatialMemo = AcceptedNumericPuzzleMemo(capacity: 8)
    private static let moveBoardMemo = AcceptedNumericPuzzleMemo(capacity: 8)
    public enum Family: String, Codable, CaseIterable, Sendable {
        case magicSquare, knightsTour, relaySowing, millPlacement, sudoku, latinSquare, binaryPuzzle, futoshiki, skyscrapers, dots, jigsawSudoku, sumCages, numberPyramid, pretwa, dashGuti, terhuchu, tigerTrap, seedCapture, ringMaze, cageMath, nonogram, queens, lightUp, loneNumbers, pegSolitaire, sowing, storehouseSowing, towerOfHanoi, waterJugs, slidingTiles, pandiagonal, huntGraph, mapColouring, shapeFit, maze, mineLogic
        // Exposed on-demand transport bands, not a claim that other engine
        // calibration or future expensive/prewarmed bands are impossible.
        public var supportedDifficulties: [Difficulty] {
            switch self {
            case .pandiagonal: PandiagonalPracticeGenerator.supportedDifficulties
            case .huntGraph: HuntPracticeGenerator.supportedDifficulties
            case .mapColouring: CalibratedPuzzleGenerator.availableDifficulties(for: .mapColouring)
            case .shapeFit: CalibratedPuzzleGenerator.availableDifficulties(for: .shapeFit)
            case .maze: CalibratedPuzzleGenerator.availableDifficulties(for: .maze)
            case .pegSolitaire, .sowing, .storehouseSowing, .towerOfHanoi, .waterJugs, .slidingTiles:
                moveBoardKind.map(CalibratedPuzzleGenerator.availableDifficulties(for:)) ?? []
            case .nonogram, .queens, .lightUp, .loneNumbers, .mineLogic:
                markGridKind.map(CalibratedPuzzleGenerator.availableDifficulties(for:)) ?? []
            case .sudoku: [.beginner, .easy, .medium].filter {
                CalibratedPuzzleGenerator.supports($0, for: .sudoku)
            }
            case .binaryPuzzle: CalibratedPuzzleGenerator.availableDifficulties(for: .takuzu)
            case .skyscrapers: CalibratedPuzzleGenerator.availableDifficulties(for: .skyscrapers)
            case .numberPyramid: NumberPyramidGenerator.supportedDifficulties
            case .pretwa, .dashGuti, .terhuchu: LeapGenerator.supportedDifficulties
            case .tigerTrap: TigerTrapGenerator.supportedDifficulties
            case .seedCapture: SeedCaptureGenerator.supportedDifficulties
            case .ringMaze: RingMazeGenerator.supportedDifficulties
            case .cageMath: CalibratedPuzzleGenerator.availableDifficulties(for: .cageMath)
            case .sumCages: CalibratedPuzzleGenerator.availableDifficulties(for: .sumCages)
            case .jigsawSudoku: CalibratedPuzzleGenerator.availableDifficulties(for: .jigsawSudoku)
            case .dots: CalibratedPuzzleGenerator.availableDifficulties(for: .kropki)
            case .futoshiki: CalibratedPuzzleGenerator.availableDifficulties(for: .futoshiki)
            case .latinSquare: [.beginner, .easy].filter {
                CalibratedPuzzleGenerator.supports($0, for: .latinSquare)
            }
            case .magicSquare: CalibratedPuzzleGenerator.availableDifficulties(for: .magicSquare)
            case .knightsTour: CalibratedPuzzleGenerator.availableDifficulties(for: .knightsTour)
            case .relaySowing: RelaySowingPracticeGenerator.supportedDifficulties
            case .millPlacement: MillPlacementGenerator.supportedDifficulties
            }
        }
        fileprivate var moveBoardKind: PuzzleKind? {
            switch self {
            case .pegSolitaire: .pegSolitaire
            case .sowing: .sowing
            case .storehouseSowing: .storehouseSowing
            case .towerOfHanoi: .towerOfHanoi
            case .waterJugs: .waterJugs
            case .slidingTiles: .slidingTiles
            default: nil
            }
        }
        fileprivate var markGridKind: PuzzleKind? {
            switch self {
            case .nonogram: .nonogram
            case .queens: .queens
            case .lightUp: .lightUp
            case .loneNumbers: .loneNumbers
            case .mineLogic: .mineLogic
            default: nil
            }
        }
        fileprivate var leapGame: LeapGame? {
            switch self {
            case .pretwa: .pretwa
            case .dashGuti: .dashGuti
            case .terhuchu: .terhuchu
            default: nil
            }
        }
        fileprivate var acceptsMoves: Bool { leapGame != nil || self == .tigerTrap || self == .huntGraph || moveBoardKind != nil }
        public var recipeVersion: Int {
            switch self {
            case .magicSquare, .knightsTour, .sudoku, .latinSquare, .binaryPuzzle, .futoshiki, .skyscrapers, .dots, .jigsawSudoku, .sumCages, .cageMath, .nonogram, .queens, .lightUp, .loneNumbers, .pegSolitaire, .sowing, .storehouseSowing, .towerOfHanoi, .waterJugs, .slidingTiles, .mapColouring, .shapeFit, .maze, .mineLogic: 2
            case .pandiagonal: PandiagonalPracticeGenerator.recipeVersion
            case .huntGraph: HuntPracticeGenerator.recipeVersion
            case .numberPyramid: NumberPyramidGenerator.recipeVersion
            case .pretwa, .dashGuti, .terhuchu: LeapGenerator.recipeVersion
            case .tigerTrap: TigerTrapGenerator.recipeVersion
            case .seedCapture: SeedCaptureGenerator.recipeVersion
            case .ringMaze: RingMazeGenerator.recipeVersion
            case .relaySowing: RelaySowingPracticeGenerator.recipeVersion
            case .millPlacement: MillPlacementGenerator.recipeVersion
            }
        }
    }
    public enum Operation: String, Codable, Sendable { case generate, evaluate }
    public enum Failure: String, Codable, Sendable {
        case requestTooLarge, invalidRequest, unsupportedSchema, unsupportedRecipe
        case unsupportedDifficulty, invalidSeed, invalidInput, unavailable
    }
    public struct Move: Codable, Equatable, Sendable {
        public let from: Int
        public let to: Int
        public init(from: Int, to: Int) { self.from = from; self.to = to }
    }
    public struct Request: Codable, Sendable {
        public let schemaVersion: Int
        public let family: Family
        public let operation: Operation
        public let recipeVersion: Int
        public let difficulty: Difficulty
        /// Canonical unsigned decimal, not a lossy JSON number. Evaluation
        /// uses the accepted seed returned by generation.
        public let seed: String
        public let entries: [Int?]?
        public let inputs: [Int]?
        public let moves: [Move]?
        public init(family: Family, operation: Operation, recipeVersion: Int, difficulty: Difficulty,
                    seed: String, entries: [Int?]? = nil, inputs: [Int]? = nil, moves: [Move]? = nil,
                    schemaVersion: Int = PracticeWireV2.schemaVersion) {
            self.family = family; self.operation = operation; self.recipeVersion = recipeVersion
            self.difficulty = difficulty; self.seed = seed; self.entries = entries; self.inputs = inputs
            self.schemaVersion = schemaVersion; self.moves = moves
        }
    }
    public struct Numeric: Codable, Equatable, Sendable {
        public let size: Int
        public let symbols: [Int]
        public let target: Int?
        public let givens: [Int?]
        /// Sudoku and Sum Cages: stable box index. Jigsaw Sudoku: stable irregular region
        /// number per row-major cell. Other families omit this metadata.
        public let regions: [Int]?
        /// Futoshiki only: existing directed adjacent-cell clues, not answers.
        public let inequalities: [Inequality]?
        /// Skyscrapers only: [left,right] per row and [top,bottom] per
        /// column. Zero means no clue. Both arrays are engine-owned.
        public let rowClues: [[Int]]?
        public let columnClues: [[Int]]?
        /// Dots only: row-major public edge codes, right + 3 × down.
        /// 0 absent, 1 consecutive, 2 double; absent interior edges are rules too.
        public let dotLayout: [Int]?
        /// Sum Cages and Cage Math: engine-owned connected public cages and arithmetic clues.
        public let cages: [Cage]?
        public let conflicts: [Int]
        public let solved: Bool
    }
    /// Shared mark-grid geometry. Only fixed public clues, input-derived
    /// conflicts and outcome are exposed; never the accepted solution.
    /// Presentation-only current piece state from validated input history.
    /// Public goal indices/amounts correspond to the already-visible goal,
    /// not a winning move sequence or any hidden solution.
    public struct MoveBoard: Codable, Equatable, Sendable {
        public let size: Int
        public let layout: [Int]
        public let entries: [Int?]
        public let path: [Int]?
        public let target: Int?
        public let goalAmounts: [Int]?
        public let legal: [Move]
        public let movesMade: Int
        public let moveLimit: Int?
        public let solved: Bool
        public let stuck: Bool
    }
    public struct MarkGrid: Codable, Equatable, Sendable {
        public let size: Int
        public let symbols: [Int]
        public let givens: [Int?]
        /// Light Up walls (-2/-1/0...4) or Lone Numbers printed digits.
        public let layout: [Int]?
        /// Nonogram row/column run lengths.
        public let rowClues: [[Int]]?
        public let columnClues: [[Int]]?
        /// Light Up cells currently lit by the player's own bulbs.
        public let litCells: [Int]?
        public let conflicts: [Int]
        public let solved: Bool
    }
    public struct Tiger: Codable, Equatable, Sendable {
        public let coordinateScale: Int
        public let points: [[Int]]
        public let segments: [[Int]]
        public let tigers: [Int]
        public let goats: [Int]
        public let legal: [Move]
        public let remainingTurns: Int
        public let status: String
    }
    public struct Seed: Codable, Equatable, Sendable {
        public let seeds: [Int]
        public let target: Int
        public let taken: Int
        public let legalPits: [Int]
        public let remainingTurns: Int
        public let status: String
    }
    public struct Maze: Codable, Equatable, Sendable {
        public let rings: Int
        public let sectors: Int
        public let entrance: Int
        public let centre: Int
        public let open: [[Int]]
        public let path: [Int]
        public let legal: [Int]
        public let solved: Bool
    }
    public struct Leap: Codable, Equatable, Sendable {
        public let coordinateScale: Int
        public let points: [[Int]]
        public let segments: [[Int]]
        public let rings: [Int]
        public let player: [Int]
        public let defender: [Int]
        public let legal: [Move]
        public let losingCount: Int
        public let remainingTurns: Int
        public let active: Int?
        public let status: String
    }
    public struct Pyramid: Codable, Equatable, Sendable {
        public let rows: Int
        public let maximumValue: Int
        public let givens: [Int?]
        public let sums: [[Int]]
        public let conflicts: [Int]
        public let solved: Bool
    }
    public struct Relay: Codable, Equatable, Sendable {
        public let pits: [Int]
        public let held: [Int]
        public let target: Int
        public let collected: Int
        public let legalPits: [Int]
        public let remainingTurns: Int
        public let status: String
    }
    public struct Mill: Codable, Equatable, Sendable {
        public let player: [Int]
        public let defender: [Int]
        public let legal: [Int]
        public let lines: [[Int]]
        public let completedLine: [Int]?
        public let remainingTurns: Int
        public let status: String
    }
    /// Public board geometry and mechanical outcome, never piece positions
    /// from the accepted answer or the solution through a maze.
    public struct Spatial: Codable, Equatable, Sendable {
        public let size: Int
        public let symbols: [Int]
        public let givens: [Int?]
        /// Map: region index per cell. Maze: public opening bit masks.
        public let layout: [Int]?
        /// Shape fitting: normalized canonical relative coordinates per piece.
        public let pieces: [[[Int]]]?
        /// Maze: two actual exterior openings.
        public let openings: [Int]?
        public let conflicts: [Int]?
        public let completedPieces: [Int]?
        /// Present only for an explicit edit or anchor query; ordinary
        /// generation/evaluation returns the existing input-only geometry.
        public let editedEntries: [Int?]?
        public let legalAnchors: [Int]?
        /// Canonical orientation index order for native piece controls.
        public let pieceOrientations: [[[[Int]]]]?
        public let solved: Bool
    }
    public struct Response: Codable, Equatable, Sendable {
        public let schemaVersion: Int
        public let family: Family?
        public let recipeVersion: Int?
        public let difficulty: Difficulty?
        public let seed: String?
        public let numeric: Numeric?
        public let markGrid: MarkGrid?
        public let moveBoard: MoveBoard?
        public let square: PracticeWire.Square?
        public let hunt: PracticeWire.Hunt?
        public let spatial: Spatial?
        public let relay: Relay?
        public let mill: Mill?
        public let pyramid: Pyramid?
        public let leap: Leap?
        public let tiger: Tiger?
        public let seedCapture: Seed?
        public let maze: Maze?
        public let error: Failure?
        fileprivate static func rejected(_ error: Failure) -> Self {
            .init(schemaVersion: PracticeWireV2.schemaVersion, family: nil, recipeVersion: nil,
                  difficulty: nil, seed: nil, numeric: nil, markGrid: nil, moveBoard: nil, square: nil, hunt: nil, spatial: nil, relay: nil, mill: nil, pyramid: nil, leap: nil, tiger: nil, seedCapture: nil, maze: nil, error: error)
        }
        fileprivate static func accepted(_ request: Request, seed: UInt64, numeric: Numeric? = nil, markGrid: MarkGrid? = nil, moveBoard: MoveBoard? = nil, square: PracticeWire.Square? = nil, hunt: PracticeWire.Hunt? = nil, spatial: Spatial? = nil,
                                         relay: Relay? = nil, mill: Mill? = nil, pyramid: Pyramid? = nil, leap: Leap? = nil, tiger: Tiger? = nil, seedCapture: Seed? = nil, maze: Maze? = nil) -> Self {
            .init(schemaVersion: PracticeWireV2.schemaVersion, family: request.family,
                  recipeVersion: request.recipeVersion, difficulty: request.difficulty, seed: String(seed),
                  numeric: numeric, markGrid: markGrid, moveBoard: moveBoard, square: square, hunt: hunt, spatial: spatial, relay: relay, mill: mill, pyramid: pyramid, leap: leap, tiger: tiger, seedCapture: seedCapture, maze: maze, error: nil)
        }
    }

    public static func execute(_ request: Request) -> Response {
        guard request.schemaVersion == schemaVersion else { return .rejected(.unsupportedSchema) }
        guard request.recipeVersion == request.family.recipeVersion else { return .rejected(.unsupportedRecipe) }
        guard request.family.supportedDifficulties.contains(request.difficulty) else { return .rejected(.unsupportedDifficulty) }
        guard request.seed.utf8.count <= 20, let seed = UInt64(request.seed), String(seed) == request.seed
        else { return .rejected(.invalidSeed) }
        if !request.family.acceptsMoves && request.moves != nil { return .rejected(.invalidRequest) }
        if request.operation == .generate, request.entries != nil || request.inputs != nil || request.moves != nil {
            return .rejected(.invalidInput)
        }
        switch request.family {
        case .pandiagonal, .huntGraph:
            guard request.inputs == nil else { return .rejected(.invalidInput) }
            let family: PracticeWire.Family = request.family == .pandiagonal ? .pandiagonal : .huntGraph
            let result = PracticeWire.execute(.init(family:family,operation:request.operation == .generate ? .generate : .evaluate,
                recipeVersion:request.recipeVersion,difficulty:request.difficulty,seed:request.seed,entries:request.entries,
                moves:request.moves?.map { .init(from:$0.from,to:$0.to) }),qualifiedBands:true)
            if let error = result.error { return .rejected(Failure(rawValue:error.rawValue) ?? .unavailable) }
            return .accepted(request,seed:seed,square:result.square,hunt:result.hunt)
        case .mapColouring: return spatial(request, seed: seed, kind: .mapColouring)
        case .shapeFit: return spatial(request, seed: seed, kind: .shapeFit)
        case .maze: return spatial(request, seed: seed, kind: .maze)
        case .pegSolitaire, .sowing, .storehouseSowing, .towerOfHanoi, .waterJugs, .slidingTiles:
            guard let kind = request.family.moveBoardKind else { return .rejected(.invalidRequest) }
            return moveBoard(request, seed: seed, kind: kind)
        case .nonogram, .queens, .lightUp, .loneNumbers, .mineLogic:
            guard let kind = request.family.markGridKind else { return .rejected(.invalidRequest) }
            return markGrid(request, seed: seed, kind: kind)
        case .sudoku:
            return numeric(request, seed: seed, kind: .sudoku)
        case .binaryPuzzle:
            return binary(request, seed: seed)
        case .futoshiki:
            return numeric(request, seed: seed, kind: .futoshiki)
        case .skyscrapers:
            return numeric(request, seed: seed, kind: .skyscrapers)
        case .sumCages:
            return numeric(request, seed: seed, kind: .sumCages)
        case .cageMath:
            return numeric(request, seed: seed, kind: .cageMath)
        case .numberPyramid:
            return numberPyramid(request, seed: seed)
        case .pretwa, .dashGuti, .terhuchu:
            guard let game = request.family.leapGame else { return .rejected(.invalidRequest) }
            return leap(request, seed: seed, game: game)
        case .tigerTrap:
            return tiger(request, seed: seed)
        case .seedCapture:
            return seedCapture(request, seed: seed)
        case .ringMaze:
            return ringMaze(request, seed: seed)
        case .jigsawSudoku:
            return numeric(request, seed: seed, kind: .jigsawSudoku)
        case .dots:
            return numeric(request, seed: seed, kind: .kropki)
        case .latinSquare:
            return numeric(request, seed: seed, kind: .latinSquare)
        case .magicSquare, .knightsTour:
            return numeric(request, seed: seed, kind: request.family == .magicSquare ? .magicSquare : .knightsTour)
        case .relaySowing:
            guard let inputs = tacticalInputs(request, range: 0..<7) else { return .rejected(.invalidInput) }
            guard let puzzle = RelaySowingPracticeGenerator.replay(recipeVersion: request.recipeVersion,
                difficulty: request.difficulty, seed: seed) else { return .rejected(.unavailable) }
            var state = RelaySowingPracticeSession(puzzle: puzzle)
            for input in inputs { guard state.play(pit: input) != nil else { return .rejected(.invalidInput) } }
            return .accepted(request, seed: puzzle.seed, relay: .init(pits: state.pits, held: state.held,
                target: puzzle.target, collected: state.collected, legalPits: state.legalPits,
                remainingTurns: state.turnsRemaining, status: state.status.rawValue))
        case .millPlacement:
            guard let inputs = tacticalInputs(request, range: 0..<24) else { return .rejected(.invalidInput) }
            guard let puzzle = MillPlacementGenerator.replay(recipeVersion: request.recipeVersion,
                difficulty: request.difficulty, seed: seed) else { return .rejected(.unavailable) }
            var state = MillPlacementSession(puzzle: puzzle)
            for input in inputs { guard state.play(point: input) != nil else { return .rejected(.invalidInput) } }
            return .accepted(request, seed: puzzle.seed, mill: .init(player: state.player,
                defender: state.defender, legal: state.legal, lines: MillPlacementGenerator.lines,
                completedLine: state.completedLine, remainingTurns: state.remaining, status: state.status.rawValue))
        }
    }

    private static func spatial(_ request: Request, seed: UInt64, kind: PuzzleKind) -> Response {
        let isMaze = kind == .maze
        let flat: [Int]
        if request.operation == .evaluate {
            if isMaze {
                // Two indices per literal undirected edge. 255 edges at most
                // for a 16-square perfect maze, within the existing byte cap.
                guard request.entries == nil, let inputs = request.inputs,
                      inputs.count <= 510, inputs.count % 2 == 0,
                      inputs.allSatisfy({ (0..<256).contains($0) }) else { return .rejected(.invalidInput) }
                flat = inputs
            } else {
                guard let entries = request.entries,
                      (1...100).contains(entries.count),
                      entries.allSatisfy({ $0.map { (0...8).contains($0) } ?? true })
                else { return .rejected(.invalidInput) }
                if let command = request.inputs {
                    guard (kind == .mapColouring && command.count == 2) ||
                          (kind == .shapeFit && command.count == 3) else { return .rejected(.invalidInput) }
                    flat = command
                } else { flat = [] }
            }
        } else { flat = [] }
        let puzzle = request.operation == .generate
            ? CalibratedPuzzleGenerator.generate(kind: kind, difficulty: request.difficulty, seed: seed)
            : (spatialMemo.lookup(kind: kind, band: request.difficulty, seed: seed)
                ?? CalibratedPuzzleGenerator.replay(kind: kind, difficulty: request.difficulty, seed: seed))
        guard let p = puzzle, p.kind == kind, p.difficulty == request.difficulty,
              request.operation == .generate || p.seed == seed,
              p.givens.count == p.cellCount, p.solution.count == p.cellCount
        else { return .rejected(.unavailable) }
        var edges = Set<MazeEdge>()
        var pieces: [[[Int]]]? = nil
        var openings: [Int]? = nil
        var completedPieces: [Int]? = nil
        var conflicts: [Int]? = nil
        var entries = request.entries ?? p.startEntries
        var editedEntries: [Int?]? = nil
        var legalAnchors: [Int]? = nil
        var pieceOrientations: [[[[Int]]]]? = nil
        guard entries.count == p.cellCount,
              zip(p.givens, entries).allSatisfy({ $0 == nil || $0 == $1 }),
              entries.enumerated().allSatisfy({ i, value in p.givens[i] != nil || (value.map(p.symbols.contains) ?? true) })
        else { return .rejected(.invalidInput) }
        switch kind {
        case .maze:
            guard [5,7,10,13,16].contains(p.size), let layout = p.layout,
                  layout.count == p.cellCount, layout.allSatisfy({ (0...15).contains($0) })
            else { return .rejected(.unavailable) }
            let ends = spatialMazeOpenings(size: p.size, layout: layout)
            guard ends.count == 2, flat.count <= 2 * (p.cellCount - 1)
            else { return .rejected(.invalidInput) }
            for i in stride(from: 0, to: flat.count, by: 2) {
                let a = flat[i], b = flat[i+1]
                guard layout.indices.contains(a), layout.indices.contains(b),
                      MazePath.neighbors(of: a, in: p).contains(b),
                      MazePath.neighbors(of: b, in: p).contains(a),
                      edges.insert(MazeEdge(a,b)).inserted else { return .rejected(.invalidInput) }
            }
            openings = ends
        case .mapColouring:
            guard [5,6,7,9,10].contains(p.size), let layout = p.layout,
                  layout.count == p.cellCount, layout.allSatisfy({ (0..<26).contains($0) }),
                  Set(layout) == Set(0..<MapColouring.regionCount(layout)), p.symbols == [1,2,3,4]
            else { return .rejected(.unavailable) }
            if !flat.isEmpty {
                let colour = flat[1] == 0 ? nil : flat[1]
                guard !BoardOutcome.isComplete(in:p,entries:entries,mazeEdges:[],movesMade:0),
                      let edited = SpatialInput.mapEdit(in:p,entries:entries,at:flat[0],colour:colour)
                else { return .rejected(.invalidInput) }
                entries = edited; editedEntries = edited
            }
            conflicts = Rules.conflicts(in: p, entries: entries).sorted()
        case .shapeFit:
            guard [5,6].contains(p.size), p.layout == nil, p.givens.allSatisfy({ $0 == nil || $0 == 0 })
            else { return .rejected(.unavailable) }
            let relative = ShapeFit.pieces(of: p.solution, n: p.size).map(ShapeFit.canonical)
            guard (2...8).contains(relative.count), relative.allSatisfy({ (3...5).contains($0.count) })
            else { return .rejected(.unavailable) }
            pieces = relative.map { $0.map { [$0.row,$0.column] } }
            pieceOrientations = (1...relative.count).map { id in
                SpatialInput.shapeOrientations(in:p,piece:id).map { shape in shape.map { [$0.row,$0.column] } }
            }
            if !flat.isEmpty {
                let piece = flat[0], orientation = flat[1], anchor = flat[2]
                guard !BoardOutcome.isComplete(in:p,entries:entries,mazeEdges:[],movesMade:0),
                      SpatialInput.validShapeBoard(in:p,entries:entries),
                      (1...relative.count).contains(piece) else { return .rejected(.invalidInput) }
                if orientation == -1 && anchor == -1 {
                    guard let edited = SpatialInput.shapeRemove(in:p,entries:entries,piece:piece)
                    else { return .rejected(.invalidInput) }
                    entries = edited; editedEntries = edited
                } else {
                    let options = SpatialInput.shapeOrientations(in:p,piece:piece)
                    guard options.indices.contains(orientation) else { return .rejected(.invalidInput) }
                    let shape = options[orientation]
                    if anchor == -1 {
                        legalAnchors = SpatialInput.shapeAnchors(in:p,entries:entries,piece:piece,shape:shape)
                    } else {
                        guard let edited = SpatialInput.shapePlace(in:p,entries:entries,piece:piece,shape:shape,anchor:anchor)
                        else { return .rejected(.invalidInput) }
                        entries = edited; editedEntries = edited
                        legalAnchors = SpatialInput.shapeAnchors(in:p,entries:entries,piece:piece,shape:shape)
                    }
                }
            }
            completedPieces = Rules.completedGroups(in:p, entries:entries).sorted()
            conflicts = Rules.conflicts(in:p, entries:entries).sorted()
        default: return .rejected(.invalidRequest)
        }
        spatialMemo.remember(p)
        return .accepted(request, seed:p.seed, spatial:.init(size:p.size,symbols:p.symbols,givens:p.givens,
            layout:p.layout,pieces:pieces,openings:openings,conflicts:conflicts,completedPieces:completedPieces,
            editedEntries:editedEntries,legalAnchors:legalAnchors,pieceOrientations:pieceOrientations,
            solved:BoardOutcome.isComplete(in:p,entries:entries,mazeEdges:edges,movesMade:0)))
    }

    private static func moveBoard(_ request: Request, seed: UInt64, kind: PuzzleKind) -> Response {
        guard request.entries == nil, request.inputs == nil else { return .rejected(.invalidInput) }
        let moves: [Move]
        let puzzle: Puzzle?
        switch request.operation {
        case .generate:
            moves = []
            puzzle = CalibratedPuzzleGenerator.generate(kind: kind, difficulty: request.difficulty, seed: seed)
        case .evaluate:
            guard let supplied = request.moves, supplied.count <= 160,
                  supplied.allSatisfy({ (0..<64).contains($0.from) && (0..<64).contains($0.to) })
            else { return .rejected(.invalidInput) }
            moves = supplied
            puzzle = moveBoardMemo.lookup(kind: kind, band: request.difficulty, seed: seed)
                ?? CalibratedPuzzleGenerator.replay(kind: kind, difficulty: request.difficulty, seed: seed)
        }
        guard let puzzle, puzzle.kind == kind, puzzle.difficulty == request.difficulty,
              request.operation == .generate || puzzle.seed == seed,
              (3...8).contains(puzzle.size), let layout = puzzle.layout,
              layout.count == puzzle.cellCount, puzzle.givens.count == puzzle.cellCount,
              puzzle.solution.count == puzzle.cellCount
        else { return .rejected(.unavailable) }
        let path: [Int]?, target: Int?, goalAmounts: [Int]?
        switch kind {
        case .pegSolitaire:
            guard PegSolitaire.isWellFormed(puzzle),
                  let hole = puzzle.solution.firstIndex(of: 1) else { return .rejected(.unavailable) }
            path = nil; target = hole; goalAmounts = nil
        case .sowing:
            guard Sowing.isWellFormed(puzzle) else { return .rejected(.unavailable) }
            let ring = Sowing.ring(puzzle.size)
            path = ring; target = ring.first; goalAmounts = nil
        case .storehouseSowing:
            guard StorehouseSowing.isWellFormed(puzzle) else { return .rejected(.unavailable) }
            let pits = StorehouseSowing.path(puzzle.size)
            path = pits; target = pits.first; goalAmounts = nil
        case .towerOfHanoi:
            guard TowerOfHanoi.isWellFormed(puzzle) else { return .rejected(.unavailable) }
            path = nil; target = TowerOfHanoi.target(puzzle); goalAmounts = nil
        case .waterJugs:
            guard WaterJugs.isWellFormed(puzzle) else { return .rejected(.unavailable) }
            path = nil; target = nil; goalAmounts = Array(puzzle.solution.prefix(3))
        case .slidingTiles:
            guard SlidingTiles.isWellFormed(puzzle) else { return .rejected(.unavailable) }
            path = nil; target = nil; goalAmounts = nil
        default: return .rejected(.invalidRequest)
        }
        let limit = MoveRules.moveLimit(of: puzzle)
        guard limit.map({ (1...160).contains($0) }) ?? true else { return .rejected(.unavailable) }
        var entries = puzzle.startEntries
        guard entries.count == puzzle.cellCount else { return .rejected(.unavailable) }
        for (i, move) in moves.enumerated() {
            guard !BoardOutcome.isComplete(in:puzzle,entries:entries,mazeEdges:[],movesMade:i),
                  limit.map({ i < $0 }) ?? true else { return .rejected(.invalidInput) }
            let action = PuzzleMove(from:move.from,to:move.to)
            guard MoveRules.legalMoves(in:puzzle,entries:entries).contains(action),
                  let next = MoveRules.result(of:action,in:puzzle,entries:entries), next != entries
            else { return .rejected(.invalidInput) }
            entries = next
        }
        let solved = BoardOutcome.isComplete(in:puzzle,entries:entries,mazeEdges:[],movesMade:moves.count)
        let open = !solved && (limit.map({ moves.count < $0 }) ?? true)
        let legal = open ? MoveRules.legalMoves(in:puzzle,entries:entries).map { Move(from:$0.from,to:$0.to) } : []
        moveBoardMemo.remember(puzzle)
        return .accepted(request,seed:puzzle.seed,moveBoard:.init(size:puzzle.size,layout:layout,entries:entries,
            path:path,target:target,goalAmounts:goalAmounts,legal:legal,movesMade:moves.count,
            moveLimit:limit,solved:solved,stuck:!solved && legal.isEmpty))
    }

    private static func markGrid(_ request: Request, seed: UInt64, kind: PuzzleKind) -> Response {
        guard request.inputs == nil else { return .rejected(.invalidInput) }
        let sizes: Set<Int>
        switch kind {
        case .nonogram: sizes = [5, 8, 10, 12]
        case .queens: sizes = [5, 6, 7, 8, 10]
        case .lightUp: sizes = [6, 7, 8, 10, 12]
        case .loneNumbers: sizes = [5, 6, 8, 10]
        case .mineLogic: sizes = [5, 6]
        default: return .rejected(.invalidRequest)
        }
        let puzzle: Puzzle?
        switch request.operation {
        case .generate:
            puzzle = CalibratedPuzzleGenerator.generate(kind: kind, difficulty: request.difficulty, seed: seed)
        case .evaluate:
            guard let entries = request.entries, sizes.contains(where: { $0 * $0 == entries.count }),
                  entries.allSatisfy({ $0.map { $0 == 0 || $0 == 1 } ?? true })
            else { return .rejected(.invalidInput) }
            puzzle = markGridMemo.lookup(kind: kind, band: request.difficulty, seed: seed)
                ?? CalibratedPuzzleGenerator.replay(kind: kind, difficulty: request.difficulty, seed: seed)
        }
        guard let puzzle, puzzle.kind == kind, puzzle.difficulty == request.difficulty,
              request.operation == .generate || puzzle.seed == seed, sizes.contains(puzzle.size),
              puzzle.givens.count == puzzle.cellCount, puzzle.symbols == [0, 1],
              puzzle.cages == nil, puzzle.inequalities.isEmpty
        else { return .rejected(.unavailable) }
        let entries = request.entries ?? puzzle.startEntries
        guard entries.count == puzzle.cellCount,
              zip(puzzle.givens, entries).allSatisfy({ $0 == nil || $0 == $1 }),
              entries.allSatisfy({ $0.map { $0 == 0 || $0 == 1 } ?? true })
        else { return .rejected(.invalidInput) }
        let layout: [Int]?, rows: [[Int]]?, cols: [[Int]]?, lit: [Int]?
        switch kind {
        case .nonogram:
            let n = puzzle.size
            func validRuns(_ runs: [[Int]]) -> Bool {
                runs.count == n && runs.allSatisfy { line in
                    line.allSatisfy { (1...n).contains($0) } && line.reduce(0,+) + max(0,line.count-1) <= n
                }
            }
            guard puzzle.layout == nil, puzzle.givens.allSatisfy({ $0 == nil }),
                  validRuns(puzzle.rowClues), validRuns(puzzle.columnClues)
            else { return .rejected(.unavailable) }
            layout = nil; rows = puzzle.rowClues; cols = puzzle.columnClues; lit = nil
        case .queens:
            guard puzzle.layout == nil, puzzle.rowClues.isEmpty, puzzle.columnClues.isEmpty,
                  puzzle.givens.allSatisfy({ $0 == nil || $0 == 1 })
            else { return .rejected(.unavailable) }
            layout = nil; rows = nil; cols = nil; lit = nil
        case .lightUp:
            guard let walls = puzzle.layout, walls.count == puzzle.cellCount,
                  walls.allSatisfy({ (-2...4).contains($0) }),
                  zip(walls,puzzle.givens).allSatisfy({ $0 == -1 ? $1 == nil : $1 == 0 }),
                  puzzle.rowClues.isEmpty, puzzle.columnClues.isEmpty
            else { return .rejected(.unavailable) }
            layout = walls; rows = nil; cols = nil
            lit = Rules.litCells(in: puzzle, entries: entries).sorted()
        case .mineLogic:
            guard let numbers=puzzle.layout,numbers.count==puzzle.cellCount,
                  numbers.allSatisfy({(-1...8).contains($0)}),
                  zip(numbers,puzzle.givens).allSatisfy({$0 == -1 ? $1 == nil : $1 == 0}),
                  puzzle.rowClues.isEmpty,puzzle.columnClues.isEmpty
            else{return .rejected(.unavailable)}
            layout=numbers;rows=nil;cols=nil;lit=nil
        case .loneNumbers:
            guard let numbers = puzzle.layout, numbers.count == puzzle.cellCount,
                  numbers.allSatisfy({ (1...puzzle.size).contains($0) }),
                  puzzle.givens.allSatisfy({ $0 == nil }),
                  puzzle.rowClues.isEmpty, puzzle.columnClues.isEmpty
            else { return .rejected(.unavailable) }
            layout = numbers; rows = nil; cols = nil; lit = nil
        default: return .rejected(.invalidRequest)
        }
        // Large calibrated mark grids can be expensive to replay for every
        // tap. Reuse only the validated immutable accepted recipe, not the
        // root seed or input/result; each evaluation still checks actual marks.
        markGridMemo.remember(puzzle)
        return .accepted(request, seed: puzzle.seed, markGrid: .init(size: puzzle.size, symbols: puzzle.symbols,
            givens: puzzle.givens, layout: layout, rowClues: rows, columnClues: cols, litCells: lit,
            conflicts: Rules.conflicts(in: puzzle, entries: entries).sorted(),
            solved: BoardOutcome.isComplete(in: puzzle, entries: entries, mazeEdges: [], movesMade: 0)))
    }

    private static func numeric(_ request: Request, seed: UInt64, kind: PuzzleKind) -> Response {
        guard request.inputs == nil else { return .rejected(.invalidInput) }
        let puzzle: Puzzle?
        switch request.operation {
        case .generate:
            puzzle = CalibratedPuzzleGenerator.generate(kind: kind, difficulty: request.difficulty, seed: seed)
        case .evaluate:
            // No oversized/malformed attempts enter an expensive generator.
            guard let entries = request.entries, !entries.isEmpty, entries.count <= 100,
                  entries.allSatisfy({ $0.map { (1...100).contains($0) } ?? true })
            else { return .rejected(.invalidInput) }
            // Sudoku V2 is specifically the existing calibrated 9×9 family.
            // Reject wrong cardinality/digits before invoking any generator.
            if kind == .sudoku {
                guard entries.count == Sudoku.size * Sudoku.size,
                      entries.allSatisfy({ $0.map { (1...Sudoku.size).contains($0) } ?? true })
                else { return .rejected(.invalidInput) }
            }
            // Latin Square uses only the calibrated existing n×n numeric
            // family. Bound the exact permitted cardinalities and symbols
            // before running the generator; the accepted board decides its n.
            if kind == .latinSquare {
                guard let size = (5...8).first(where: { $0 * $0 == entries.count }),
                      entries.allSatisfy({ $0.map { (1...size).contains($0) } ?? true })
                else { return .rejected(.invalidInput) }
            }
            if kind == .futoshiki {
                let sizes = futoshikiSizes(request.difficulty)
                guard let size = sizes.first(where: { $0 * $0 == entries.count }),
                      entries.allSatisfy({ $0.map { (1...size).contains($0) } ?? true })
                else { return .rejected(.invalidInput) }
            }
            if kind == .skyscrapers {
                guard let size = skyscraperSizes(request.difficulty).first(where: { $0 * $0 == entries.count }),
                      entries.allSatisfy({ $0.map { (1...size).contains($0) } ?? true })
                else { return .rejected(.invalidInput) }
            }
            if kind == .cageMath {
                guard let size = cageMathSizes(request.difficulty).first(where: { $0 * $0 == entries.count }),
                      entries.allSatisfy({ $0.map { (1...size).contains($0) } ?? true })
                else { return .rejected(.invalidInput) }
            }
            if kind == .sumCages {
                guard let size = sumCagesSizes(request.difficulty).first(where: { $0 * $0 == entries.count }),
                      entries.allSatisfy({ $0.map { (1...size).contains($0) } ?? true })
                else { return .rejected(.invalidInput) }
            }
            if kind == .jigsawSudoku {
                guard let size = jigsawSizes(request.difficulty).first(where: { $0 * $0 == entries.count }),
                      entries.allSatisfy({ $0.map { (1...size).contains($0) } ?? true })
                else { return .rejected(.invalidInput) }
            }
            if kind == .kropki {
                guard let size = dotsSizes(request.difficulty).first(where: { $0 * $0 == entries.count }),
                      entries.allSatisfy({ $0.map { (1...size).contains($0) } ?? true })
                else { return .rejected(.invalidInput) }
            }
            if kind == .sumCages, let memoized = sumCagesMemo.lookup(kind: kind, band: request.difficulty, seed: seed) {
                puzzle = memoized
            } else if kind == .cageMath, let memoized = cageMathMemo.lookup(kind: kind, band: request.difficulty, seed: seed) {
                puzzle = memoized
            } else {
                puzzle = numericMemo.lookup(kind: kind, band: request.difficulty, seed: seed)
                    ?? CalibratedPuzzleGenerator.replay(kind: kind, difficulty: request.difficulty, seed: seed)
            }
        }
        guard let puzzle, puzzle.kind == kind, puzzle.difficulty == request.difficulty,
              request.operation == .generate || puzzle.seed == seed else { return .rejected(.unavailable) }
        // Do not silently admit a miniature or variant board through this route.
        if kind == .sudoku {
            guard puzzle.size == Sudoku.size, puzzle.layout == nil else { return .rejected(.unavailable) }
        }
        if kind == .latinSquare {
            guard (5...8).contains(puzzle.size), puzzle.layout == nil, puzzle.inequalities.isEmpty,
                  puzzle.symbols == Array(1...puzzle.size) else { return .rejected(.unavailable) }
        }
        if kind == .futoshiki {
            guard futoshikiSizes(request.difficulty).contains(puzzle.size),
                  puzzle.layout == nil, puzzle.cages == nil,
                  puzzle.rowClues.isEmpty, puzzle.columnClues.isEmpty,
                  puzzle.symbols == Array(1...puzzle.size),
                  validFutoshikiSigns(puzzle.inequalities, size: puzzle.size)
            else { return .rejected(.unavailable) }
        }
        if kind == .skyscrapers {
            guard skyscraperSizes(request.difficulty).contains(puzzle.size), puzzle.layout == nil, puzzle.cages == nil,
                  puzzle.inequalities.isEmpty, puzzle.symbols == Array(1...puzzle.size),
                  validSkyscraperClues(puzzle.rowClues, puzzle.columnClues, size: puzzle.size)
            else { return .rejected(.unavailable) }
        }
        if kind == .sumCages {
            guard sumCagesSizes(request.difficulty).contains(puzzle.size),
                  puzzle.layout == nil, puzzle.inequalities.isEmpty,
                  puzzle.rowClues.isEmpty, puzzle.columnClues.isEmpty,
                  puzzle.symbols == Array(1...puzzle.size),
                  let cages = puzzle.cages, validSumCages(cages, size: puzzle.size)
            else { return .rejected(.unavailable) }
            // The accepted seed is the only replay identity. Cached puzzle
            // data is internal, immutable and bounded; every evaluation
            // still validates entries and runs the real rules below.
            sumCagesMemo.remember(puzzle)
        }
        if kind == .cageMath {
            guard cageMathSizes(request.difficulty).contains(puzzle.size),
                  puzzle.layout == nil, puzzle.inequalities.isEmpty,
                  puzzle.rowClues.isEmpty, puzzle.columnClues.isEmpty,
                  puzzle.symbols == Array(1...puzzle.size),
                  let cages = puzzle.cages, validCageMath(cages, size: puzzle.size, difficulty: request.difficulty)
            else { return .rejected(.unavailable) }
            cageMathMemo.remember(puzzle)
        }
        if kind == .jigsawSudoku {
            guard jigsawSizes(request.difficulty).contains(puzzle.size),
                  puzzle.cages == nil, puzzle.inequalities.isEmpty,
                  puzzle.rowClues.isEmpty, puzzle.columnClues.isEmpty,
                  puzzle.symbols == Array(1...puzzle.size),
                  let layout = puzzle.layout, Regions.isJigsaw(n: puzzle.size, layout: layout)
            else { return .rejected(.unavailable) }
        }
        if kind == .kropki {
            guard dotsSizes(request.difficulty).contains(puzzle.size),
                  puzzle.cages == nil, puzzle.inequalities.isEmpty,
                  puzzle.rowClues.isEmpty, puzzle.columnClues.isEmpty,
                  puzzle.symbols == Array(1...puzzle.size),
                  let layout = puzzle.layout, validDotLayout(layout, size: puzzle.size)
            else { return .rejected(.unavailable) }
        }
        let entries = request.entries ?? puzzle.startEntries
        guard entries.count == puzzle.cellCount,
              zip(puzzle.givens, entries).allSatisfy({ $0 == nil || $0 == $1 }),
              entries.allSatisfy({ $0.map(puzzle.symbols.contains) ?? true })
        else { return .rejected(.invalidInput) }
        // The calibrated generator proves uniqueness. The engine's solution
        // is used internally only for exact completion, as native practice
        // already does; no answer is exported anywhere in the response.
        numericMemo.remember(puzzle)
        let target = kind == .magicSquare ? puzzle.size * (puzzle.cellCount + 1) / 2 : nil
        let regions: [Int]?
        switch kind {
        case .sudoku:
            regions = (0..<puzzle.cellCount).map { Sudoku.box($0 / puzzle.size, $0 % puzzle.size) }
        case .sumCages:
            let (height, width) = SumCages.box(puzzle.size)
            regions = (0..<puzzle.cellCount).map {
                ($0 / puzzle.size / height) * (puzzle.size / width) + ($0 % puzzle.size / width)
            }
        case .jigsawSudoku:
            regions = puzzle.layout
        default:
            regions = nil
        }
        return .accepted(request, seed: puzzle.seed, numeric: .init(size: puzzle.size, symbols: puzzle.symbols,
            target: target, givens: puzzle.givens, regions: regions,
            inequalities: kind == .futoshiki ? puzzle.inequalities : nil,
            rowClues: kind == .skyscrapers ? puzzle.rowClues : nil,
            columnClues: kind == .skyscrapers ? puzzle.columnClues : nil,
            dotLayout: kind == .kropki ? puzzle.layout : nil,
            cages: kind == .sumCages || kind == .cageMath ? puzzle.cages : nil,
            conflicts: Rules.conflicts(in: puzzle, entries: entries).sorted(),
            solved: entries == puzzle.solution.map(Optional.some)))
    }

    /// Internal Check-only access to the very same certified accepted replay.
    /// The old public evaluate path, request bytes and response stay unchanged.
    static func cageMathPuzzleForCheck(difficulty: Difficulty, seed: String, entries: [Int?]) -> Puzzle? {
        let admitted = execute(.init(family: .cageMath, operation: .evaluate,
            recipeVersion: Family.cageMath.recipeVersion, difficulty: difficulty, seed: seed, entries: entries))
        guard admitted.error == nil, admitted.numeric != nil, admitted.seed == seed,
              let acceptedSeed = UInt64(seed) else { return nil }
        // On WASI the cache is intentionally disabled, so replay deterministically.
        return cageMathMemo.lookup(kind: .cageMath, band: difficulty, seed: acceptedSeed)
            ?? CalibratedPuzzleGenerator.replay(kind: .cageMath, difficulty: difficulty, seed: acceptedSeed)
    }

    // Existing calibrated Cage Math uses Latin rows/columns, not Sudoku boxes.
    static func cageMathSizes(_ difficulty: Difficulty) -> [Int] {
        switch difficulty {
        case .beginner: [4]
        // Calibrated Easy may replay any legacy tier, including Expert's 7×7.
        case .easy: [4, 5, 6, 7]
        case .medium, .hard: [5, 6, 7]
        default: []
        }
    }

    private static func validCageMath(_ cages: [Cage], size: Int, difficulty: Difficulty) -> Bool {
        guard !cages.isEmpty, cages.count <= size * size,
              SumCages.coversGrid(n: size, cages: cages) else { return false }
        return cages.allSatisfy { cage in
            let count = cage.cells.count
            // Beginner uses only the legacy Beginner source (nominal two
            // cells plus one folded singleton). Calibrated Easy also admits
            // the larger legacy tiers (nominal three plus one singleton).
            // Keep the historical bounds for the other admitted bands.
            let maximumMembers = difficulty == .beginner ? 3 : difficulty == .easy ? 4 : size
            guard (1...maximumMembers).contains(count) else { return false }
            switch cage.operation {
            case .add: return (count...count * size).contains(cage.target)
            case .multiply: return count >= 2 && (1...(0..<count).reduce(1) { product, _ in product * size }).contains(cage.target)
            case .subtract: return count == 2 && (1..<size).contains(cage.target)
            case .divide: return count == 2 && (2...size).contains(cage.target)
            }
        }
    }

    // Calibrated Sum Cages uses six-by-six and nine-by-nine legacy sources.
    private static func sumCagesSizes(_ difficulty: Difficulty) -> [Int] {
        switch difficulty {
        case .beginner: [6]
        case .easy, .medium, .hard: [6, 9]
        default: []
        }
    }

    private static func validSumCages(_ cages: [Cage], size: Int) -> Bool {
        guard !cages.isEmpty, cages.count <= size * size,
              SumCages.coversGrid(n: size, cages: cages) else { return false }
        return cages.allSatisfy { cage in
            let count = cage.cells.count
            guard cage.operation == .add, (1...size).contains(count) else { return false }
            // Every digit is distinct within a cage; reject impossible totals.
            return (count * (count + 1) / 2...count * (2 * size - count + 1) / 2).contains(cage.target)
        }
    }

    // Actual legacy sizes reachable by these two calibrated bands.
    private static func jigsawSizes(_ difficulty: Difficulty) -> [Int] {
        switch difficulty {
        case .beginner: [6]
        case .easy: [6, 7, 8]
        case .medium: [8]
        case .hard: [8, 9]
        default: []
        }
    }

    // Match only the sizes reachable by the existing calibrated legacy
    // sources, not a new geometry selected by a consumer.
    private static func dotsSizes(_ difficulty: Difficulty) -> [Int] {
        switch difficulty {
        case .beginner: [4, 5]
        case .easy: [4, 5, 6, 7]
        case .medium: [6, 7]
        default: []
        }
    }

    private static func validDotLayout(_ layout: [Int], size: Int) -> Bool {
        guard layout.count == size * size else { return false }
        return layout.enumerated().allSatisfy { i, code in
            (0...8).contains(code) &&
            (i % size != size - 1 || code % 3 == 0) &&
            (i / size != size - 1 || code / 3 == 0)
        }
    }

    // Both exposed Skyscrapers bands use legacy Beginner/Easy (4x4),
    // Hard (6x6) and Expert (7x7), not a synthetic 5x5 variant.
    private static func skyscraperSizes(_ difficulty: Difficulty) -> [Int] {
        switch difficulty {
        case .beginner, .easy: [4, 6, 7]
        case .medium: [4, 5, 7]
        case .hard: [5, 6, 7]
        case .expert: [7]
        }
    }

    private static func validSkyscraperClues(_ rows: [[Int]], _ columns: [[Int]], size: Int) -> Bool {
        guard rows.count == size, columns.count == size else { return false }
        let clues = rows + columns
        return clues.allSatisfy { pair in
            pair.count == 2 && pair.allSatisfy { (0...size).contains($0) }
        } && clues.joined().contains(where: { $0 > 0 })
    }

    // These are the existing calibrated legacy source sizes, not new
    // puzzle variants. Only the two bounded on-demand bands are admitted.
    private static func futoshikiSizes(_ difficulty: Difficulty) -> [Int] {
        switch difficulty {
        case .beginner: [4, 5]
        case .easy: [5, 6, 7]
        case .medium, .hard: [6, 7]
        default: []
        }
    }

    private static func validFutoshikiSigns(_ signs: [Inequality], size: Int) -> Bool {
        let count = size * size
        guard !signs.isEmpty, signs.count <= 2 * size * (size - 1) else { return false }
        var pairs = Set<Int>()
        for sign in signs {
            let a = sign.less, b = sign.greater
            guard (0..<count).contains(a), (0..<count).contains(b),
                  abs(a / size - b / size) + abs(a % size - b % size) == 1,
                  pairs.insert(min(a, b) * count + max(a, b)).inserted
            else { return false }
        }
        return true
    }

    /// Binary zero is a real symbol, not an empty cell. Keep this route's
    /// distinct bounded shapes and 0/1 domain separate from the earlier
    /// 1...100 numeric admission, preserving every previous response.
    private static func binary(_ request: Request, seed: UInt64) -> Response {
        guard request.inputs == nil else { return .rejected(.invalidInput) }
        // Actual calibrated sources: Beginner legacy 6/8, Medium legacy 10/12.
        let sizes: [Int] = request.difficulty == .beginner ? [6, 8] : (request.difficulty == .expert ? [12] : [10, 12])
        let puzzle: Puzzle?
        switch request.operation {
        case .generate:
            puzzle = CalibratedPuzzleGenerator.generate(kind: .takuzu, difficulty: request.difficulty, seed: seed)
        case .evaluate:
            guard let entries = request.entries,
                  sizes.contains(where: { $0 * $0 == entries.count }),
                  entries.allSatisfy({ $0.map { $0 == 0 || $0 == 1 } ?? true })
            else { return .rejected(.invalidInput) }
            puzzle = numericMemo.lookup(kind: .takuzu, band: request.difficulty, seed: seed)
                ?? CalibratedPuzzleGenerator.replay(kind: .takuzu, difficulty: request.difficulty, seed: seed)
        }
        guard let puzzle, puzzle.kind == .takuzu, puzzle.difficulty == request.difficulty,
              request.operation == .generate || puzzle.seed == seed,
              sizes.contains(puzzle.size), puzzle.layout == nil, puzzle.inequalities.isEmpty,
              puzzle.rowClues.isEmpty, puzzle.columnClues.isEmpty, puzzle.cages == nil,
              puzzle.symbols == [0, 1] else { return .rejected(.unavailable) }
        let entries = request.entries ?? puzzle.startEntries
        guard entries.count == puzzle.cellCount,
              zip(puzzle.givens, entries).allSatisfy({ $0 == nil || $0 == $1 }),
              entries.allSatisfy({ $0.map { $0 == 0 || $0 == 1 } ?? true })
        else { return .rejected(.invalidInput) }
        numericMemo.remember(puzzle)
        return .accepted(request, seed: puzzle.seed, numeric: .init(size: puzzle.size, symbols: puzzle.symbols,
            target: nil, givens: puzzle.givens, regions: nil, inequalities: nil,
            rowClues: nil, columnClues: nil, dotLayout: nil, cages: nil, conflicts: Rules.conflicts(in: puzzle, entries: entries).sorted(),
            solved: entries == puzzle.solution.map(Optional.some)))
    }

    private static func numberPyramid(_ request: Request, seed: UInt64) -> Response {
        guard request.inputs == nil else { return .rejected(.invalidInput) }
        if request.operation == .evaluate {
            guard let entries = request.entries,
                  entries.count == NumberPyramidGenerator.cellCount,
                  entries.allSatisfy({ $0.map { (1...NumberPyramidGenerator.maximumValue).contains($0) } ?? true })
            else { return .rejected(.invalidInput) }
        }
        guard let puzzle = NumberPyramidGenerator.replay(recipeVersion: request.recipeVersion,
            difficulty: request.difficulty, seed: seed), puzzle.seed == seed,
            puzzle.givens.count == NumberPyramidGenerator.cellCount else { return .rejected(.unavailable) }
        let entries = request.entries ?? puzzle.givens
        guard zip(puzzle.givens, entries).allSatisfy({ $0 == nil || $0 == $1 })
        else { return .rejected(.invalidInput) }
        return .accepted(request, seed: puzzle.seed, pyramid: .init(rows: NumberPyramidGenerator.rows,
            maximumValue: NumberPyramidGenerator.maximumValue, givens: puzzle.givens,
            sums: NumberPyramidGenerator.sums, conflicts: puzzle.conflicts(entries).sorted(), solved: puzzle.isSolved(entries)))
    }

    private static func leap(_ request: Request, seed: UInt64, game: LeapGame) -> Response {
        guard request.entries == nil, request.inputs == nil else { return .rejected(.invalidInput) }
        let moves: [Move]
        switch request.operation {
        case .generate: moves = []
        case .evaluate:
            guard let supplied = request.moves, supplied.count <= 27,
                  supplied.allSatisfy({ $0.from != $0.to && game.points.indices.contains($0.from) && game.points.indices.contains($0.to) })
            else { return .rejected(.invalidInput) }
            moves = supplied
        }
        guard let puzzle = LeapGenerator.replay(game: game, recipeVersion: request.recipeVersion,
                difficulty: request.difficulty, seed: seed), puzzle.seed == seed else { return .rejected(.unavailable) }
        var state = LeapSession(puzzle: puzzle)
        for move in moves { guard state.play(from: move.from, to: move.to) != nil else { return .rejected(.invalidInput) } }
        // Normalized drawing coordinates only, not a rule graph approximation.
        // Fixed integer scale avoids cross-language float/JSON rounding ambiguity.
        let scale = 10_000
        let points = game.points.map { [Int(($0.x * Double(scale)).rounded()), Int(($0.y * Double(scale)).rounded())] }
        let rings = game.rings.map { Int(($0 * Double(scale)).rounded()) }
        return .accepted(request, seed: seed, leap: .init(coordinateScale: scale, points: points,
            segments: game.segments, rings: rings, player: state.player, defender: state.defender,
            legal: state.legal.map { .init(from: $0.from, to: $0.to) }, losingCount: game.losingCount,
            remainingTurns: state.remaining, active: state.active, status: state.status.rawValue))
    }

    private static func tiger(_ request: Request, seed: UInt64) -> Response {
        guard request.entries == nil, request.inputs == nil else { return .rejected(.invalidInput) }
        let moves: [Move]
        if request.operation == .generate { moves = [] }
        else {
            let limit = request.difficulty == .beginner ? 1 : 2
            guard let supplied = request.moves, supplied.count <= limit,
                  supplied.allSatisfy({ $0.from != $0.to && (0..<25).contains($0.from) && (0..<25).contains($0.to) })
            else { return .rejected(.invalidInput) }
            moves = supplied
        }
        guard let puzzle = TigerTrapGenerator.replay(recipeVersion: request.recipeVersion,difficulty: request.difficulty,seed: seed),
              puzzle.seed == seed else { return .rejected(.unavailable) }
        var state = TigerTrapSession(puzzle: puzzle)
        for move in moves { guard state.play(from:move.from,to:move.to) != nil else { return .rejected(.invalidInput) } }
        let scale = 10_000
        let points = TigerTrapGenerator.points.map { [Int(($0.x * Double(scale)).rounded()),Int(($0.y * Double(scale)).rounded())] }
        return .accepted(request, seed:seed,tiger:.init(coordinateScale:scale,points:points,segments:TigerTrapGenerator.segments,
            tigers:state.tigers,goats:state.goats,legal:state.legal.map { .init(from:$0.from,to:$0.to) },
            remainingTurns:state.remaining,status:state.status.rawValue))
    }

    private static func seedCapture(_ request: Request, seed: UInt64) -> Response {
        guard request.entries == nil, request.moves == nil else { return .rejected(.invalidInput) }
        let inputs: [Int]
        if request.operation == .generate { inputs = [] }
        else {
            let limit = request.difficulty == .beginner ? 1 : request.difficulty == .easy ? 2 : 3
            guard let supplied = request.inputs, supplied.count <= limit, supplied.allSatisfy({ (0..<6).contains($0) })
            else { return .rejected(.invalidInput) }
            inputs = supplied
        }
        guard let puzzle = SeedCaptureGenerator.replay(recipeVersion:request.recipeVersion,difficulty:request.difficulty,seed:seed),
              puzzle.seed == seed else { return .rejected(.unavailable) }
        var state = SeedCaptureSession(puzzle:puzzle)
        for pit in inputs { guard state.play(pit:pit) != nil else { return .rejected(.invalidInput) } }
        return .accepted(request,seed:seed,seedCapture:.init(seeds:state.seeds,target:puzzle.target,taken:state.taken,
            legalPits:state.legal,remainingTurns:state.remaining,status:state.status.rawValue))
    }

    private static func ringMaze(_ request: Request, seed: UInt64) -> Response {
        guard request.entries == nil, request.moves == nil else { return .rejected(.invalidInput) }
        // A canonical current path excludes the entrance and contains no repeated
        // cells. The caller may shorten the path to represent an undo/backtrack.
        let inputs: [Int]
        if request.operation == .generate { inputs = [] }
        else {
            guard let supplied = request.inputs, supplied.count <= RingMazeGenerator.centre,
                  supplied.allSatisfy({ (1...RingMazeGenerator.centre).contains($0) }),
                  Set(supplied).count == supplied.count else { return .rejected(.invalidInput) }
            inputs = supplied
        }
        guard let puzzle = RingMazeGenerator.replay(recipeVersion:request.recipeVersion,difficulty:request.difficulty,seed:seed),
              puzzle.seed == seed else { return .rejected(.unavailable) }
        var state = RingMazeSession(puzzle:puzzle)
        for cell in inputs { guard state.move(to:cell) else { return .rejected(.invalidInput) } }
        guard state.path == [RingMazeGenerator.entrance] + inputs else { return .rejected(.invalidInput) }
        return .accepted(request,seed:seed,maze:.init(rings:RingMazeGenerator.rings,sectors:RingMazeGenerator.sectors,
            entrance:RingMazeGenerator.entrance,centre:RingMazeGenerator.centre,open:puzzle.open,path:state.path,legal:state.legal,solved:state.solved))
    }

    private static func tacticalInputs(_ request: Request, range: Range<Int>) -> [Int]? {
        guard request.entries == nil else { return nil }
        if request.operation == .generate { return [] }
        let maximumTurns = request.difficulty == .beginner ? 1 : (request.difficulty == .medium ? 3 : 2)
        guard let inputs = request.inputs, inputs.count <= maximumTurns,
              inputs.allSatisfy(range.contains) else { return nil }
        return inputs
    }

    public static func handle(_ data: Data) -> Data {
        let response: Response
        // Unknown fields (including caller-supplied answers) cannot be
        // admitted silently by Codable's default extra-field behavior.
        let fields: Set<String> = ["schemaVersion", "family", "operation", "recipeVersion", "difficulty", "seed", "entries", "inputs"]
        if data.count > maximumRequestBytes { response = .rejected(.requestTooLarge) }
        else if let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                let request = try? JSONDecoder().decode(Request.self, from: data),
                Set(object.keys).isSubset(of: !request.family.acceptsMoves ? fields : fields.union(["moves"])),
                (object["moves"] == nil || (request.family.acceptsMoves &&
                    (object["moves"] as? [[String: Any]])?.allSatisfy({ Set($0.keys) == ["from", "to"] }) == true)) {
            // Before V2 admitted these family names, any request
            // using them on this ABI was rejected as invalidRequest. Keep
            // the existing wrong-schema wire response byte-for-byte while
            // admitting only explicitly versioned V2 requests.
            if request.schemaVersion != schemaVersion,
               [.pandiagonal,.huntGraph,.mineLogic].contains(request.family) {
                response = .rejected(.invalidRequest)
            } else {
                response = execute(request)
            }
        } else { response = .rejected(.invalidRequest) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(response)) ?? Data("{\"error\":\"unavailable\",\"schemaVersion\":2}".utf8)
    }
}

// Disambiguate the classic maze mechanics from the existing ring-maze
// response type nested inside PracticeWireV2.
private func spatialMazeOpenings(size:Int, layout:[Int]) -> [Int] {
    Maze.openings(n:size,layout:layout)
}
