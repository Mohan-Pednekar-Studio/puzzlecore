import Foundation

/// Ordered mechanical note-peer traversal. The consumer chooses if notes are
/// enabled and any Sudoku box geometry applicable to the admitted board.
/// Duplicates intentionally preserve the original row/column/group visit order;
/// an edit ledger records only the first removal that changes a note.
package enum BoardNoteGeometry {
    package static func orderedPeers(in puzzle: Puzzle, cell: Int, sudokuBoxSize: Int?) -> [Int] {
        let n = puzzle.size
        guard (1...100).contains(n), (0..<(n*n)).contains(cell), puzzle.givens.count == n*n else { return [] }
        if puzzle.kind == .magicSquare || puzzle.kind == .knightsTour {
            return Array(0..<puzzle.cellCount)
        }
        let row = cell / n, column = cell % n
        var peers: [Int] = []
        for k in 0..<n {
            peers.append(row*n+k)
            peers.append(k*n+column)
        }
        if puzzle.kind == .sudoku, let boxSize = sudokuBoxSize {
            guard (1...n).contains(boxSize), n % boxSize == 0 else { return [] }
            let r0 = (row / boxSize) * boxSize, c0 = (column / boxSize) * boxSize
            for dr in 0..<boxSize { for dc in 0..<boxSize { peers.append((r0 + dr)*n + c0 + dc) } }
        }
        // Jigsaw regions, sum-cage boxes and sum cages also hold each number once.
        var groups: [[Int]] = []
        switch puzzle.kind {
        case .jigsawSudoku: groups = Regions.groups(puzzle.layout ?? [])
        case .sumCages: groups = SumCages.boxes(n) + (puzzle.cages ?? []).map(\.cells)
        default: break
        }
        for group in groups where group.contains(cell) {
            guard group.allSatisfy({ (0..<puzzle.cellCount).contains($0) }) else { return [] }
            peers.append(contentsOf: group)
        }
        return peers
    }
}
