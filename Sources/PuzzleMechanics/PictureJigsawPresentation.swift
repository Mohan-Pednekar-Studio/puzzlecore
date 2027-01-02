/// Read-only drawing contract for every picture jigsaw renderer. All scene
/// coordinates are integer units; devices merely map units to points/pixels.
/// The image is supplied by the consumer in the full assembled rectangle.
public struct PictureJigsawSelection: Codable, Equatable, Sendable {
    public let pieceID: Int
    /// Relative clockwise quarter-turns from the seeded tray pose.
    public let quarterTurns: Int

    public init(pieceID: Int, quarterTurns: Int) {
        self.pieceID = pieceID
        self.quarterTurns = quarterTurns
    }
}

/// SVG/Canvas/CoreGraphics convention: x'=a*x+c*y+tx, y'=b*x+d*y+ty.
/// Input coordinates address the entire source picture, not a cell crop.
public struct PictureJigsawImageTransform: Codable, Equatable, Sendable {
    public let a: Int
    public let b: Int
    public let c: Int
    public let d: Int
    public let tx: Int
    public let ty: Int

    fileprivate func apply(_ point: PictureJigsawPoint) -> PictureJigsawPoint {
        .init(x: a*point.x+c*point.y+tx, y: b*point.x+d*point.y+ty)
    }
}

public struct PictureJigsawDrawingBounds: Codable, Equatable, Sendable {
    public let minX: Int
    public let minY: Int
    public let maxX: Int
    public let maxY: Int
}

public struct PictureJigsawDrawing: Codable, Equatable, Sendable {
    public let pieceID: Int
    /// Nil means tray-local coordinates. Non-nil means board-absolute coordinates.
    public let cell: Int?
    public let rotation: Int
    public let sourceToScene: PictureJigsawImageTransform
    public let clipOutline: [PictureJigsawPoint]
    public let bounds: PictureJigsawDrawingBounds
    /// Top/right/bottom/left facing the player in this drawing's current pose.
    public let screenEdges: [Int]
}

public struct PictureJigsawPresentation: Codable, Equatable, Sendable {
    public let rows: Int
    public let columns: Int
    public let unitsPerCell: Int
    public let pictureWidth: Int
    public let pictureHeight: Int
    public let selection: PictureJigsawSelection?
    public let canRotate: Bool
    public let canUndo: Bool
    public let solved: Bool
    /// Stable seeded tray order; selected piece includes its temporary rotation.
    public let tray: [PictureJigsawDrawing]
    /// Accepted pieces in cell order, each in absolute board coordinates.
    public let placed: [PictureJigsawDrawing]
    /// Nil cell entries are encoded as JSON null. Cell controls remain visible.
    public let cells: [Int?]

    /// Draw the authoritative state, with optional ephemeral tray selection.
    /// Invalid, already placed, or forbidden rotations cannot produce a scene.
    /// This never decides move legality; PictureJigsawSession.place owns that.
    public static func make(session: PictureJigsawSession,
                            selection: PictureJigsawSelection? = nil) -> Self? {
        let puzzle = session.puzzle
        let units = PictureJigsawGenerator.unitsPerCell
        if let selection {
            guard puzzle.pieces.indices.contains(selection.pieceID),
                  (0..<4).contains(selection.quarterTurns),
                  puzzle.allowsRotation || selection.quarterTurns == 0,
                  !session.placements.contains(where: { $0.pieceID == selection.pieceID })
            else { return nil }
        }
        var cells = Array<Int?>(repeating: nil, count: puzzle.rows*puzzle.columns)
        var placed: [PictureJigsawDrawing] = []
        for placement in session.placements {
            let piece = puzzle.pieces[placement.pieceID]
            cells[placement.cell] = piece.id
            placed.append(drawing(piece: piece, cell: placement.cell,
                                  rotation: (piece.initialQuarterTurns+placement.quarterTurns)%4,
                                  columns: puzzle.columns, units: units))
        }
        let placedIDs = Set(session.placements.map(\.pieceID))
        let tray = puzzle.pieces.filter { !placedIDs.contains($0.id) }.map { piece in
            let extra = selection?.pieceID == piece.id ? selection?.quarterTurns ?? 0 : 0
            return drawing(piece: piece, cell: nil, rotation: (piece.initialQuarterTurns+extra)%4,
                           columns: puzzle.columns, units: units)
        }
        return Self(rows: puzzle.rows, columns: puzzle.columns, unitsPerCell: units,
                    pictureWidth: puzzle.columns*units, pictureHeight: puzzle.rows*units,
                    selection: selection, canRotate: puzzle.allowsRotation && selection != nil,
                    canUndo: session.canUndo, solved: session.solved, tray: tray,
                    placed: placed.sorted { ($0.cell ?? -1) < ($1.cell ?? -1) }, cells: cells)
    }

    private static func drawing(piece: PictureJigsawPiece, cell: Int?, rotation: Int,
                                columns: Int, units: Int) -> PictureJigsawDrawing {
        // Positive rotation is clockwise in the screen-coordinate system.
        let a: Int, b: Int, c: Int, d: Int, offsetX: Int, offsetY: Int
        switch rotation {
        case 1: (a,b,c,d,offsetX,offsetY) = (0,1,-1,0,units,0)
        case 2: (a,b,c,d,offsetX,offsetY) = (-1,0,0,-1,units,units)
        case 3: (a,b,c,d,offsetX,offsetY) = (0,-1,1,0,0,units)
        default: (a,b,c,d,offsetX,offsetY) = (1,0,0,1,0,0)
        }
        let boardX = (cell.map { $0 % columns } ?? 0) * units
        let boardY = (cell.map { $0 / columns } ?? 0) * units
        let o = piece.imageOrigin
        let transform = PictureJigsawImageTransform(a:a,b:b,c:c,d:d,
            tx: boardX+offsetX-a*o.x-c*o.y, ty: boardY+offsetY-b*o.x-d*o.y)
        let outline = piece.outline.map { p in
            transform.apply(.init(x:o.x+p.x,y:o.y+p.y))
        }
        // Generator always provides a nonempty valid polygon.
        let bounds = PictureJigsawDrawingBounds(minX:outline.map(\.x).min() ?? 0,
            minY:outline.map(\.y).min() ?? 0,maxX:outline.map(\.x).max() ?? 0,
            maxY:outline.map(\.y).max() ?? 0)
        let edges = (0..<4).map { piece.edges[($0+4-rotation)%4] }
        return .init(pieceID: piece.id, cell: cell, rotation: rotation,
                     sourceToScene: transform, clipOutline: outline, bounds: bounds, screenEdges: edges)
    }
}
