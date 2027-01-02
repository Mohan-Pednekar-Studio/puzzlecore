import Foundation

/// Shared local mechanical outcome rules, consumed by native product adapters. The actual reproduced puzzle's
/// solution is used internally and never returned; no rewards, time or authority.
public enum BoardOutcome {
    public static func cellMatches(in puzzle: Puzzle, entries: [Int?], cell: Int) -> Bool {
        guard entries.indices.contains(cell), puzzle.solution.indices.contains(cell) else { return false }
        if [.nonogram, .maze, .queens, .lightUp, .loneNumbers, .mineLogic].contains(puzzle.kind) {
            // Blank and crossed/kept/off-path mean the same unmarked cell.
            return (entries[cell] == 1) == (puzzle.solution[cell] == 1)
        }
        return entries[cell] == puzzle.solution[cell]
    }

    public static func isComplete(in puzzle: Puzzle, entries: [Int?], mazeEdges: Set<MazeEdge>, movesMade: Int) -> Bool {
        let n = puzzle.size
        guard (1...100).contains(n), entries.count == n*n, puzzle.givens.count == n*n,
              puzzle.solution.count == n*n, movesMade >= 0 else { return false }
        if puzzle.kind == .maze {
            let solution = MazePath.edges(in: MazePath.solution(in: puzzle))
            return !solution.isEmpty && mazeEdges == solution
        }
        return (0..<puzzle.cellCount).allSatisfy { puzzle.givens[$0] != nil || cellMatches(in:puzzle,entries:entries,cell:$0) }
            && (puzzle.moveLimit.map { movesMade <= $0 } ?? true)
    }
}
