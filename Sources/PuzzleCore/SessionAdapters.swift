import PuzzleMechanics
import Foundation

// Consumer-session and Watch input adapters; puzzle algorithms do not depend on them.

/// Watch input for the ordinary numbered knight tour. The next number is the
/// first missing one, never the solver's next square. Geometric legal landings
/// use only the visible placements/givens and the chess move rule.
public enum TinyKnightTour {
    public static func nextNumber(size: Int, entries: [Int?]) -> Int? {
        guard size == 5, entries.count == size * size else { return nil }
        let used = Set(entries.compactMap { $0 })
        return (1...(size * size)).first { !used.contains($0) }
    }

    public static func previousCell(size: Int, entries: [Int?]) -> Int? {
        guard let number = nextNumber(size: size, entries: entries), number > 1 else { return nil }
        return entries.firstIndex(of: number - 1)
    }

    public static func canPlace(size: Int, entries: [Int?], cell: Int) -> Bool {
        guard entries.indices.contains(cell), entries[cell] == nil,
              let number = nextNumber(size: size, entries: entries) else { return false }
        if number > 1 {
            guard let previous = entries.firstIndex(of: number - 1),
                  KnightsTour.isKnightMove(previous, cell, n: size) else { return false }
        }
        if let nextGiven = entries.firstIndex(of: number + 1),
           !KnightsTour.isKnightMove(cell, nextGiven, n: size) { return false }
        return true
    }

    @discardableResult
    public static func place(cell: Int, session: inout GameSession) -> Bool {
        guard session.puzzle.kind == .knightsTour, !session.completed,
              canPlace(size: session.puzzle.size, entries: session.entries, cell: cell),
              let number = nextNumber(size: session.puzzle.size, entries: session.entries) else { return false }
        return session.set(cell, to: number)
    }
}

/// Watch-sized placement of a whole public piece. A rotation/reflection and an
/// anchor determine geometry, never its solution position. Every piece placement
/// or removal is one actual GameSession Undo group.
public enum TinyShapeFit {
    public static func baseShape(piece: Int, puzzle: Puzzle) -> [GridPoint] {
        let pieces = puzzle.shapePieces
        guard piece > 0, pieces.indices.contains(piece - 1) else { return [] }
        return ShapeFit.canonical(pieces[piece - 1])
    }

    public static func rotate(_ shape: [GridPoint]) -> [GridPoint] {
        ShapeFit.normalized(shape.map { GridPoint($0.column, -$0.row) })
    }

    public static func flip(_ shape: [GridPoint]) -> [GridPoint] {
        ShapeFit.normalized(shape.map { GridPoint($0.row, -$0.column) })
    }

    public static func validBoard(_ session: GameSession) -> Bool {
        let puzzle = session.puzzle, n = puzzle.size
        guard puzzle.kind == .shapeFit, n == 5, session.entries.count == n * n,
              puzzle.givens.count == n * n, puzzle.solution.count == n * n else { return false }
        let pieces = puzzle.shapePieces
        for i in session.entries.indices {
            if let given = puzzle.givens[i] {
                if session.entries[i] != given { return false }
            } else if let value = session.entries[i], value <= 0 || !pieces.indices.contains(value - 1) {
                return false
            }
        }
        guard !pieces.isEmpty else { return false }
        for id in 1...pieces.count {
            let cells = session.entries.indices.filter { session.entries[$0] == id }
            if !cells.isEmpty {
                let shape = cells.map { GridPoint($0 / n, $0 % n) }
                guard ShapeFit.canonical(shape) == ShapeFit.canonical(pieces[id - 1]) else { return false }
            }
        }
        return true
    }

    private static func fits(piece: Int, shape: [GridPoint], anchor: Int, session: GameSession) -> [Int]? {
        let n = session.puzzle.size
        guard session.entries.indices.contains(anchor) else { return nil }
        let row = anchor / n, col = anchor % n
        var result: [Int] = []
        for square in shape {
            let r = row + square.row, c = col + square.column
            guard (0..<n).contains(r), (0..<n).contains(c) else { return nil }
            let index = r * n + c
            guard !session.isGiven(index), session.entries[index] == nil || session.entries[index] == piece else { return nil }
            result.append(index)
        }
        return result
    }

    private static func validSelection(piece: Int, shape: [GridPoint], session: GameSession) -> Bool {
        guard !session.completed, validBoard(session), piece > 0 else { return false }
        let pieces = session.puzzle.shapePieces
        return pieces.indices.contains(piece - 1) && ShapeFit.orientations(pieces[piece - 1]).contains(shape)
    }

    /// Exact cells the selected orientation covers at a visible top-left anchor;
    /// nil for outside/overlap or a shape not belonging to this real piece.
    public static func targetCells(piece: Int, shape: [GridPoint], anchor: Int, session: GameSession) -> [Int]? {
        guard validSelection(piece: piece, shape: shape, session: session) else { return nil }
        return fits(piece: piece, shape: shape, anchor: anchor, session: session)
    }

    /// Validate geometry once per display update instead of re-solving the same
    /// public shape 25 times as the Watch renders its anchor targets.
    public static func legalAnchors(piece: Int, shape: [GridPoint], session: GameSession) -> Set<Int> {
        guard validSelection(piece: piece, shape: shape, session: session) else { return [] }
        let old = Set(session.entries.indices.filter { session.entries[$0] == piece })
        return Set(session.entries.indices.filter { anchor in
            guard let cells = fits(piece: piece, shape: shape, anchor: anchor, session: session) else { return false }
            return Set(cells) != old
        })
    }

    @discardableResult
    public static func place(piece: Int, shape: [GridPoint], anchor: Int, session: inout GameSession) -> Bool {
        guard let targets = targetCells(piece: piece, shape: shape, anchor: anchor, session: session) else { return false }
        let old = Set(session.entries.indices.filter { session.entries[$0] == piece })
        let next = Set(targets)
        guard old != next else { return false }
        session.beginBatch()
        for cell in old.subtracting(next).sorted() { session.set(cell, to: nil) }
        for cell in next.subtracting(old).sorted() { session.set(cell, to: piece) }
        session.trackWholeShapeEntry(piece: piece)
        session.endBatch()
        return true
    }

    @discardableResult
    public static func remove(piece: Int, session: inout GameSession) -> Bool {
        guard !session.completed, piece > 0, validBoard(session), session.puzzle.shapePieces.indices.contains(piece - 1) else { return false }
        let cells = session.entries.indices.filter { session.entries[$0] == piece }
        guard !cells.isEmpty else { return false }
        session.beginBatch()
        for cell in cells { session.set(cell, to: nil) }
        session.endBatch()
        return true
    }
}

extension LightUp {
    /// The player's marks as solver state.
    static func state(_ s: GameSession) -> [Int] {
        s.entries.indices.map { i in s.puzzle.layout?[i] == white ? (s.entries[i] ?? -1) : 0 }
    }
}

extension LoneNumbers {
    static func state(_ s: GameSession) -> [Int] { s.entries.map { $0 ?? -1 } }
}
