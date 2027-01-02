import Foundation

/// Input-derived spatial edits. No solver or answer-position hint: each
/// operation uses only the public grid, fixed cells, region/piece geometry
/// and the player's current entries. Native renderers can share these
/// decisions instead of reimplementing legal placement.
public enum SpatialInput {
    public static func mapEdit(in puzzle: Puzzle, entries: [Int?], at cell: Int, colour: Int?) -> [Int?]? {
        let n = puzzle.size
        guard puzzle.kind == .mapColouring, (3...10).contains(n), entries.count == n*n,
              puzzle.givens.count == entries.count, let layout = puzzle.layout,
              layout.count == entries.count, layout.allSatisfy({ (0..<26).contains($0) }),
              entries.indices.contains(cell), colour.map(puzzle.symbols.contains) ?? true,
              entries.indices.allSatisfy({ i in puzzle.givens[i].map { entries[i] == $0 } ?? (entries[i].map(puzzle.symbols.contains) ?? true) })
        else { return nil }
        let region = layout[cell]
        let cells = layout.indices.filter { layout[$0] == region }
        guard cells.allSatisfy({ puzzle.givens[$0] == nil }) else { return nil }
        var result = entries
        for cell in cells { result[cell] = colour }
        return result == entries ? nil : result
    }

    private static func publicPieces(_ puzzle: Puzzle) -> [[GridPoint]]? {
        let n = puzzle.size
        guard puzzle.kind == .shapeFit, (3...8).contains(n), puzzle.solution.count == n*n,
              puzzle.givens.count == n*n, puzzle.solution.allSatisfy({ (0...8).contains($0) }),
              puzzle.givens.allSatisfy({ $0 == nil || $0 == 0 })
        else { return nil }
        let pieces = puzzle.shapePieces
        guard (2...8).contains(pieces.count), pieces.allSatisfy({ (3...5).contains($0.count) }) else { return nil }
        return pieces
    }

    public static func shapeOrientations(in puzzle: Puzzle, piece: Int) -> [[GridPoint]] {
        guard let pieces = publicPieces(puzzle), (1...pieces.count).contains(piece) else { return [] }
        return ShapeFit.orientations(pieces[piece-1])
    }

    public static func rotate(_ shape: [GridPoint]) -> [GridPoint] {
        guard sane(shape) else { return [] }
        return ShapeFit.normalized(shape.map { GridPoint($0.column, -$0.row) })
    }

    public static func flip(_ shape: [GridPoint]) -> [GridPoint] {
        guard sane(shape) else { return [] }
        return ShapeFit.normalized(shape.map { GridPoint($0.row, -$0.column) })
    }

    private static func sane(_ shape: [GridPoint]) -> Bool {
        (1...5).contains(shape.count) && Set(shape).count == shape.count &&
            shape.allSatisfy { (0..<8).contains($0.row) && (0..<8).contains($0.column) }
    }

    public static func validShapeBoard(in puzzle: Puzzle, entries: [Int?]) -> Bool {
        guard let pieces = publicPieces(puzzle), entries.count == puzzle.givens.count else { return false }
        let n = puzzle.size
        guard entries.indices.allSatisfy({ i in
            puzzle.givens[i].map { entries[i] == $0 } ?? (entries[i].map { (1...pieces.count).contains($0) } ?? true)
        }) else { return false }
        for id in 1...pieces.count {
            let cells = entries.indices.filter { entries[$0] == id }
            guard cells.isEmpty || (cells.count == pieces[id-1].count &&
                ShapeFit.canonical(cells.map { GridPoint($0/n,$0%n) }) == ShapeFit.canonical(pieces[id-1])) else { return false }
        }
        return true
    }

    private static func fits(in puzzle: Puzzle, entries: [Int?], piece: Int, shape: [GridPoint], anchor: Int) -> [Int]? {
        let n = puzzle.size
        guard entries.indices.contains(anchor) else { return nil }
        let row = anchor/n, col = anchor%n
        var result: [Int] = []
        for square in shape {
            let r = row+square.row, c = col+square.column
            guard (0..<n).contains(r), (0..<n).contains(c) else { return nil }
            let i = r*n+c
            guard puzzle.givens[i] == nil, entries[i] == nil || entries[i] == piece else { return nil }
            result.append(i)
        }
        return result
    }

    public static func shapeTargets(in puzzle: Puzzle, entries: [Int?], piece: Int, shape: [GridPoint], anchor: Int) -> [Int]? {
        guard sane(shape), validShapeBoard(in:puzzle,entries:entries),
              shapeOrientations(in:puzzle,piece:piece).contains(shape) else { return nil }
        return fits(in:puzzle,entries:entries,piece:piece,shape:shape,anchor:anchor)
    }

    public static func shapeAnchors(in puzzle: Puzzle, entries: [Int?], piece: Int, shape: [GridPoint]) -> [Int] {
        guard sane(shape), validShapeBoard(in:puzzle,entries:entries),
              shapeOrientations(in:puzzle,piece:piece).contains(shape) else { return [] }
        let old = Set(entries.indices.filter { entries[$0] == piece })
        return entries.indices.filter { anchor in
            guard let target = fits(in:puzzle,entries:entries,piece:piece,shape:shape,anchor:anchor) else { return false }
            return Set(target) != old
        }
    }

    public static func shapePlace(in puzzle: Puzzle, entries: [Int?], piece: Int, shape: [GridPoint], anchor: Int) -> [Int?]? {
        guard let target = shapeTargets(in:puzzle,entries:entries,piece:piece,shape:shape,anchor:anchor) else { return nil }
        var result = entries
        for i in result.indices where result[i] == piece { result[i] = nil }
        for i in target { result[i] = piece }
        return result == entries ? nil : result
    }

    public static func shapeRemove(in puzzle: Puzzle, entries: [Int?], piece: Int) -> [Int?]? {
        guard validShapeBoard(in:puzzle,entries:entries), !shapeOrientations(in:puzzle,piece:piece).isEmpty else { return nil }
        var result = entries
        for i in result.indices where result[i] == piece { result[i] = nil }
        return result == entries ? nil : result
    }
}
