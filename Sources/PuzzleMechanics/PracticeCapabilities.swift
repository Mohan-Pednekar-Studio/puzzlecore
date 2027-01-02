import Foundation

/// Mechanical capability inventory. Product selection and actual platform
/// renderer coverage are deliberately separate. A certified engine band does
/// not mean that the bounded input-only wire admits that band on demand.
public enum PracticeCapabilities {
    public static let schemaVersion = 1

    public enum Renderer: String, Codable, Equatable, Sendable {
        case numberGrid, markGrid, regionColouring, shapePlacement, mazePath
        case pegJumps, seedSowing, stackTransfer, jugPour, slidingGrid
        case numberPyramid, graphMoves, graphLinks, pointPlacement, ringPath
    }
    public enum Input: String, Codable, Equatable, Sendable {
        case entries, links, moves, inputs
    }
    public struct WireRoute: Codable, Equatable, Sendable {
        public let schemaVersion: Int
        public let family: String
        public let recipeVersion: Int
        public let bands: [Difficulty]
        public let input: Input
    }
    public struct Family: Codable, Equatable, Sendable {
        /// Existing PuzzleKind raw value, or existing independent practice raw
        /// family value. Wire aliases (binaryPuzzle, dots) remain route metadata.
        public let id: String
        public let recipeVersion: Int
        public let qualifiedBands: [Difficulty]
        public let renderer: Renderer
        public let routes: [WireRoute]
    }
    public struct Snapshot: Codable, Equatable, Sendable {
        public let schemaVersion: Int
        public let families: [Family]
    }

    public static func snapshot() -> Snapshot {
        let classic = PuzzleKind.allCases.map { kind in
            Family(id: kind.rawValue, recipeVersion: CalibratedPuzzleGenerator.version,
                   qualifiedBands: CalibratedPuzzleGenerator.availableDifficulties(for: kind),
                   renderer: renderer(for: kind),
                   routes: PracticeWireV2.Family.allCases.filter { classicKind(for: $0) == kind }.map(route))
        }
        let v1 = PracticeWire.Family.allCases.map { family -> Family in
            let qualified: [Difficulty], version: Int, shape: Renderer, input: Input
            switch family {
            case .pandiagonal:
                qualified = PandiagonalPracticeGenerator.supportedDifficulties
                version = PandiagonalPracticeGenerator.recipeVersion
                shape = .numberGrid; input = .entries
            case .huntGraph:
                qualified = HuntPracticeGenerator.supportedDifficulties
                version = HuntPracticeGenerator.recipeVersion
                shape = .graphMoves; input = .moves
            case .loopTree:
                qualified = LoopPracticeGenerator.supportedDifficulties
                version = LoopPracticeGenerator.recipeVersion
                shape = .graphLinks; input = .links
            }
            let extended = PracticeWireV2.Family(rawValue:family.rawValue).map { [route($0)] } ?? []
            return Family(id: family.rawValue, recipeVersion: version,
                          qualifiedBands: qualified.sorted(), renderer: shape,
                          routes: [WireRoute(schemaVersion: PracticeWire.schemaVersion,
                                            family: family.rawValue, recipeVersion: PracticeWire.recipeVersion,
                                            bands: PracticeWire.supportedDifficulties.sorted(), input: input)] + extended)
        }
        let v2 = PracticeWireV2.Family.allCases.compactMap { family -> Family? in
            let qualified: [Difficulty], shape: Renderer
            switch family {
            case .relaySowing:
                qualified = RelaySowingPracticeGenerator.supportedDifficulties; shape = .seedSowing
            case .millPlacement:
                qualified = MillPlacementGenerator.supportedDifficulties; shape = .pointPlacement
            case .numberPyramid:
                qualified = NumberPyramidGenerator.supportedDifficulties; shape = .numberPyramid
            case .pretwa, .dashGuti, .terhuchu:
                qualified = LeapGenerator.supportedDifficulties; shape = .graphMoves
            case .tigerTrap:
                qualified = TigerTrapGenerator.supportedDifficulties; shape = .graphMoves
            case .seedCapture:
                qualified = SeedCaptureGenerator.supportedDifficulties; shape = .seedSowing
            case .ringMaze:
                qualified = RingMazeGenerator.supportedDifficulties; shape = .ringPath
            case .magicSquare, .knightsTour, .sudoku, .latinSquare, .binaryPuzzle,
                 .futoshiki, .skyscrapers, .dots, .jigsawSudoku, .sumCages, .cageMath, .nonogram, .queens, .lightUp, .loneNumbers, .pegSolitaire, .sowing, .storehouseSowing, .towerOfHanoi, .waterJugs, .slidingTiles, .pandiagonal, .huntGraph, .mapColouring, .shapeFit, .maze, .mineLogic:
                return nil
            }
            return Family(id: family.rawValue, recipeVersion: family.recipeVersion,
                          qualifiedBands: qualified.sorted(), renderer: shape, routes: [route(family)])
        }
        return Snapshot(schemaVersion: schemaVersion, families: (classic + v1 + v2).sorted { $0.id < $1.id })
    }

    /// Deterministic, input-free metadata; no seeds, boards, solutions,
    /// product names, difficulty substitutions or player data.
    public static func encodedJSON() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(snapshot())
    }

    private static func classicKind(for family: PracticeWireV2.Family) -> PuzzleKind? {
        switch family {
        case .magicSquare: .magicSquare
        case .knightsTour: .knightsTour
        case .sudoku: .sudoku
        case .latinSquare: .latinSquare
        case .binaryPuzzle: .takuzu
        case .futoshiki: .futoshiki
        case .skyscrapers: .skyscrapers
        case .dots: .kropki
        case .jigsawSudoku: .jigsawSudoku
        case .sumCages: .sumCages
        case .cageMath: .cageMath
        case .nonogram: .nonogram
        case .queens: .queens
        case .lightUp: .lightUp
        case .loneNumbers: .loneNumbers
        case .mineLogic: .mineLogic
        case .pegSolitaire: .pegSolitaire
        case .sowing: .sowing
        case .storehouseSowing: .storehouseSowing
        case .towerOfHanoi: .towerOfHanoi
        case .waterJugs: .waterJugs
        case .slidingTiles: .slidingTiles
        case .mapColouring: .mapColouring
        case .shapeFit: .shapeFit
        case .maze: .maze
        case .relaySowing, .millPlacement, .numberPyramid, .pretwa, .dashGuti,
             .terhuchu, .tigerTrap, .seedCapture, .ringMaze, .pandiagonal, .huntGraph: nil
        }
    }
    private static func route(_ family: PracticeWireV2.Family) -> WireRoute {
        let input: Input
        switch family {
        case .huntGraph, .pretwa, .dashGuti, .terhuchu, .tigerTrap, .pegSolitaire, .sowing, .storehouseSowing, .towerOfHanoi, .waterJugs, .slidingTiles: input = .moves
        case .relaySowing, .millPlacement, .seedCapture, .ringMaze, .maze: input = .inputs
        case .magicSquare, .knightsTour, .sudoku, .latinSquare, .binaryPuzzle,
             .futoshiki, .skyscrapers, .dots, .jigsawSudoku, .sumCages, .numberPyramid, .cageMath, .nonogram, .queens, .lightUp, .loneNumbers, .pandiagonal, .mapColouring, .shapeFit, .mineLogic:
            input = .entries
        }
        return WireRoute(schemaVersion: PracticeWireV2.schemaVersion, family: family.rawValue,
                         recipeVersion: family.recipeVersion, bands: family.supportedDifficulties.sorted(), input: input)
    }
    private static func renderer(for kind: PuzzleKind) -> Renderer {
        switch kind {
        case .sudoku, .futoshiki, .latinSquare, .magicSquare, .knightsTour,
             .skyscrapers, .kropki, .jigsawSudoku, .sumCages, .cageMath: .numberGrid
        case .takuzu, .nonogram, .queens, .lightUp, .loneNumbers, .mineLogic: .markGrid
        case .mapColouring: .regionColouring
        case .shapeFit: .shapePlacement
        case .maze: .mazePath
        case .pegSolitaire: .pegJumps
        case .sowing, .storehouseSowing: .seedSowing
        case .towerOfHanoi: .stackTransfer
        case .waterJugs: .jugPour
        case .slidingTiles: .slidingGrid
        }
    }
}
