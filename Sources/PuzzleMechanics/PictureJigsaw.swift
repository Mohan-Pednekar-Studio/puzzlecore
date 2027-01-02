import Foundation

/// Local picture-piece assembly, separate from Jigsaw Sudoku and sliding
/// tiles. The mechanics own cuts, tray order, rotation and accepted placement;
/// the consumer supplies an appropriate image and its accessible presentation.
public enum PictureJigsawGenerator {
    public static let recipeVersion = 1
    public static let unitsPerCell = 1_000
    /// Two bounded structural practice levels. These are not certifications
    /// on the common logical-difficulty ladder and cannot enter ranked play.
    public static let supportedLevels: [PictureJigsawLevel] = [
        .init(difficulty: .beginner, rows: 3, columns: 3, allowsRotation: false),
        .init(difficulty: .easy, rows: 4, columns: 4, allowsRotation: true)
    ]
    public static var supportedDifficulties: [Difficulty] { supportedLevels.map(\.difficulty) }

    public static func generate(difficulty: Difficulty, seed: UInt64) -> PictureJigsawPuzzle? {
        guard let level = supportedLevels.first(where: { $0.difficulty == difficulty }) else { return nil }
        let size = level.rows
        let rotations = level.allowsRotation
        // Separate immutable seed domain, never consume an existing recipe's RNG.
        var rng = SeededRandom(seed: Seeds.combine(seed, Seeds.code(for: "picture-jigsaw-v1"),
                                                      Seeds.code(for: difficulty)))
        let count = size * size
        var edges = Array(repeating: [0, 0, 0, 0], count: count)
        func nextEdge(_ rng: inout SeededRandom) -> Int {
            let profile = 1 + rng.int(below: 3)
            return rng.int(below: 2) == 0 ? profile : -profile
        }
        for row in 0..<size {
            for column in 0..<size {
                let cell = row * size + column
                if column + 1 < size {
                    let edge = nextEdge(&rng)
                    edges[cell][1] = edge
                    edges[cell + 1][3] = -edge
                }
                if row + 1 < size {
                    let edge = nextEdge(&rng)
                    edges[cell][2] = edge
                    edges[cell + size][0] = -edge
                }
            }
        }

        // Piece IDs are opaque tray indices, not board cell indices.
        var order = rng.shuffled(Array(0..<count))
        if order == Array(0..<count) { order.swapAt(0, 1) }
        var turns = (0..<count).map { _ in rotations ? rng.int(below: 4) : 0 }
        if rotations && turns.allSatisfy({ $0 == 0 }) { turns[0] = 1 }
        let pieces = order.enumerated().map { id, cell in
            PictureJigsawPiece(id: id,
                               imageOrigin: .init(x: (cell % size) * unitsPerCell,
                                                 y: (cell / size) * unitsPerCell),
                               edges: edges[cell], outline: outline(edges[cell]),
                               initialQuarterTurns: turns[id])
        }
        return .init(seed: seed, difficulty: difficulty, recipeVersion: recipeVersion,
                     rows: size, columns: size, allowsRotation: rotations, pieces: pieces,
                     placementsByPiece: order)
    }

    public static func replay(recipeVersion: Int, difficulty: Difficulty, seed: UInt64) -> PictureJigsawPuzzle? {
        guard recipeVersion == Self.recipeVersion else { return nil }
        return generate(difficulty: difficulty, seed: seed)
    }

    // Symmetric, matched tab/blank lobes. All coordinates are integer units
    // independent of device/image resolution. Reverse the sign for the
    // neighbour and traverse in reverse, producing the exact same cut.
    static func edgeContour(_ value: Int) -> [PictureJigsawPoint] {
        guard (-3...3).contains(value) else { return [] }
        guard value != 0 else { return [.init(x: 0, y: 0), .init(x: unitsPerCell, y: 0)] }
        let halfWidth: Int, neck: Int, depth: Int
        switch abs(value) {
        case 1: (halfWidth, neck, depth) = (155, 55, 115)
        case 2: (halfWidth, neck, depth) = (185, 65, 145)
        default: (halfWidth, neck, depth) = (130, 43, 95)
        }
        let sign = value > 0 ? 1 : -1
        let raw = [(0, 0), (500-neck, 0), (500-neck+8, depth/4),
                   (500-halfWidth, depth/2), (500-halfWidth+15, depth*3/4),
                   (500-halfWidth/2, depth), (500, depth+12),
                   (500+halfWidth/2, depth), (500+halfWidth-15, depth*3/4),
                   (500+halfWidth, depth/2), (500+neck-8, depth/4),
                   (500+neck, 0), (unitsPerCell, 0)]
        return raw.map { .init(x: $0.0, y: sign * $0.1) }
    }

    private static func outline(_ edges: [Int]) -> [PictureJigsawPoint] {
        var result: [PictureJigsawPoint] = []
        for side in 0..<4 {
            // Each side excludes its final point; the next side begins there.
            for p in edgeContour(edges[side]).dropLast() {
                switch side {
                case 0: result.append(.init(x: p.x, y: -p.y))
                case 1: result.append(.init(x: unitsPerCell+p.y, y: p.x))
                case 2: result.append(.init(x: unitsPerCell-p.x, y: unitsPerCell+p.y))
                default: result.append(.init(x: -p.y, y: unitsPerCell-p.x))
                }
            }
        }
        return result // closed by the renderer
    }
}

public struct PictureJigsawLevel: Codable, Equatable, Sendable {
    public let difficulty: Difficulty
    public let rows: Int
    public let columns: Int
    public let allowsRotation: Bool
}

public struct PictureJigsawPoint: Codable, Equatable, Sendable {
    public let x: Int
    public let y: Int
}

public struct PictureJigsawPiece: Codable, Equatable, Sendable {
    public let id: Int
    /// Public image crop origin in assembled-image units. Pixels at relative
    /// outline coordinates sample the source image at imageOrigin + point.
    /// This visual metadata necessarily locates the image fragment; it is not
    /// a secret solver or evidence for trusted competitive play.
    public let imageOrigin: PictureJigsawPoint
    /// Top/right/bottom/left: zero flat, positive tab, negative blank;
    /// magnitude identifies the shared shape profile. Useful for semantic
    /// descriptions for players who cannot rely on image colours.
    public let edges: [Int]
    /// Closed polygon, clockwise in screen coordinates at zero rotation.
    /// Negative/local overflow coordinates encode interlocking tabs.
    public let outline: [PictureJigsawPoint]
    /// Initial displayed clockwise quarter-turns from the source orientation.
    public let initialQuarterTurns: Int
}

public struct PictureJigsawPuzzle: Equatable, Sendable {
    public let seed: UInt64
    public let difficulty: Difficulty
    public let recipeVersion: Int
    public let rows: Int
    public let columns: Int
    public let allowsRotation: Bool
    public let pieces: [PictureJigsawPiece]
    // Mapping stays inside the engine; there is no explicit answer vector in
    // the wire. Public crop geometry remains inherently inspectable.
    fileprivate let placementsByPiece: [Int]
}

public struct PictureJigsawPlacement: Codable, Equatable, Sendable {
    public let pieceID: Int
    /// Row-major cell index on the assembled board.
    public let cell: Int
    /// Clockwise quarter-turns applied relative to the initial tray pose.
    public let quarterTurns: Int

    public init(pieceID: Int, cell: Int, quarterTurns: Int) {
        self.pieceID = pieceID
        self.cell = cell
        self.quarterTurns = quarterTurns
    }
}

/// Input-only, bounded local session. Image content, persistence, undo
/// confirmation, rewards and account scope belong to the consumer.
public struct PictureJigsawSession: Equatable, Sendable {
    public let puzzle: PictureJigsawPuzzle
    public private(set) var placements: [PictureJigsawPlacement] = []

    public init(puzzle: PictureJigsawPuzzle) { self.puzzle = puzzle }
    public var solved: Bool { placements.count == puzzle.pieces.count }
    public var canUndo: Bool { !placements.isEmpty && !solved }

    /// Unavailable, wrong or duplicate placements leave state untouched.
    /// A piece snaps only when its actual source crop and orientation match.
    @discardableResult
    public mutating func place(_ placement: PictureJigsawPlacement) -> Bool {
        guard !solved,
              puzzle.pieces.indices.contains(placement.pieceID),
              puzzle.pieces.indices.contains(placement.cell),
              (0..<4).contains(placement.quarterTurns),
              puzzle.allowsRotation || placement.quarterTurns == 0,
              !placements.contains(where: { $0.pieceID == placement.pieceID || $0.cell == placement.cell }),
              puzzle.placementsByPiece[placement.pieceID] == placement.cell,
              (puzzle.pieces[placement.pieceID].initialQuarterTurns + placement.quarterTurns) % 4 == 0
        else { return false }
        placements.append(placement)
        return true
    }

    @discardableResult
    public mutating func undo() -> Bool {
        guard canUndo else { return false }
        placements.removeLast()
        return true
    }

    public static func restore(puzzle: PictureJigsawPuzzle, placements: [PictureJigsawPlacement]) -> Self? {
        guard placements.count <= puzzle.pieces.count else { return nil }
        var session = Self(puzzle: puzzle)
        for placement in placements {
            guard session.place(placement) else { return nil }
        }
        return session
    }
}
