import XCTest
@testable import PuzzleCore
@testable import PuzzleMechanics

final class BoardNoteGeometryCompatibilityTests: XCTestCase {
    /// Original unchanged traversal written independently as a reference-only
    /// test oracle. Do not use the new geometry helper to calculate expectations.
    private func legacyPeerOrder(_ puzzle: Puzzle, cell: Int) -> [Int] {
        let n = puzzle.size
        if puzzle.kind == .magicSquare || puzzle.kind == .knightsTour { return Array(0..<puzzle.cellCount) }
        let r = cell/n, c = cell%n
        var order = (0..<n).flatMap { [r*n+$0,$0*n+c] }
        if puzzle.kind == .sudoku && (n == 9 || TinySudoku.matches(puzzle)) {
            let b=n == 9 ? 3 : 2
            for dr in 0..<b { for dc in 0..<b { order.append(((r/b)*b+dr)*n+(c/b)*b+dc) } }
        }
        switch puzzle.kind {
        case .jigsawSudoku: order += Regions.groups(puzzle.layout ?? []).filter { $0.contains(cell) }.flatMap { $0 }
        case .sumCages: order += (SumCages.boxes(n)+(puzzle.cages ?? []).map(\.cells)).filter { $0.contains(cell) }.flatMap { $0 }
        default: break
        }
        return order
    }
    func testReleasedRepresentativeBoardsPreserveAcceptedActionsAndExactNoteLedger() throws {
        let kinds = PuzzleKind.releasedKindsV1
        XCTAssertEqual(kinds.count, 23)
        var numberGridCount = 0
        for kind in kinds {
            let p = PuzzleGenerator.generate(kind:kind,difficulty:.easy,seed:371)
            XCTAssertTrue(PuzzleValidator.validate(p).isValid, "\(kind)")
            if kind.usesNumberPad { numberGridCount += 1; try exerciseNumberNotes(p) }
            else {
                // A real edit for every other representative family only; notes
                // are not a normal input for these kinds. No artificial note state.
                var game = GameSession(puzzle:p)
                if kind.isMoveBased { XCTAssertTrue(game.make(try XCTUnwrap(game.legalMoves.first)), "\(kind)") }
                else if kind == .maze { XCTAssertTrue(game.drawMaze(Array(MazePath.solution(in:p).prefix(2)))) }
                else {
                    let cell=try XCTUnwrap(p.givens.indices.first { p.givens[$0] == nil })
                    if kind == .mapColouring { XCTAssertTrue(game.setRegion(of:cell,to:p.solution[cell])) }
                    else { XCTAssertTrue(game.set(cell,to:p.solution[cell]), "\(kind)") }
                }
                XCTAssertTrue(game.notes.allSatisfy(\.isEmpty), "\(kind)")
            }
        }
        XCTAssertEqual(numberGridCount, 10)
    }
    func testRecognizedCompactSudokuRetainsItsActualNoteAndUndoGeometry() throws {
        let p = TinySudoku.generate(seed:371)
        XCTAssertTrue(PuzzleValidator.validate(p).isValid)
        try exerciseNumberNotes(p)
    }
    private func exerciseNumberNotes(_ p: Puzzle) throws {
        var game = GameSession(puzzle:p)
        let open=p.givens.indices.filter { p.givens[$0] == nil }
        let cell=try XCTUnwrap(open.first)
        XCTAssertGreaterThan(open.count,1,"\(p.kind)")
        let value = p.solution[cell], another = try XCTUnwrap(p.symbols.first { $0 != value })
        for index in open {
            XCTAssertTrue(game.toggleNote(value,at:index), "\(p.kind)")
            XCTAssertTrue(game.toggleNote(another,at:index), "\(p.kind)")
        }
        let notes=game.notes, entries=game.entries, history=game.history
        // Account for the edited cell's own cleared notes before peer cleanup.
        var seen:Set<Int>=[cell]
        let removals=legacyPeerOrder(p,cell:cell).filter { notes[$0].contains(value) && seen.insert($0).inserted }
        XCTAssertTrue(game.set(cell,to:value), "\(p.kind)")
        let added=Array(game.history.dropFirst(history.count))
        XCTAssertEqual(added.map(\.cell),[cell]+removals,"\(p.kind) ordered undo ledger")
        XCTAssertEqual(Set(added.map(\.group)).count,1,"\(p.kind) one undo group")
        XCTAssertEqual(game.notes[cell],[])
        for index in open where index != cell {
            XCTAssertEqual(game.notes[index],removals.contains(index) ? [another] : [value,another],"\(p.kind) peer \(index)")
        }
        XCTAssertEqual(game.undo(),cell,"\(p.kind)")
        XCTAssertEqual(game.notes,notes,"\(p.kind) restored notes")
        XCTAssertEqual(game.entries,entries,"\(p.kind) restored entries")
        XCTAssertEqual(game.history,history,"\(p.kind) preserved original ledger")
    }
}
