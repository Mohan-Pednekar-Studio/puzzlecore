import XCTest
@testable import PuzzleMechanics

final class BoardOutcomeTests: XCTestCase {
    func testActualBinaryBoardsTreatBlankAndCrossAsEquivalentButNotMark() throws {
        for kind in [PuzzleKind.nonogram,.queens,.lightUp,.loneNumbers] {
            let p = PuzzleGenerator.generate(kind:kind,difficulty:.easy,seed:721)
            XCTAssertTrue(PuzzleValidator.validate(p).isValid)
            var entries:[Int?]=p.solution.map { $0 == 1 ? 1 : nil }
            XCTAssertTrue(BoardOutcome.isComplete(in:p,entries:entries,mazeEdges:[],movesMade:0),"\(kind)")
            for i in entries.indices where p.solution[i] != 1 {
                entries[i]=0
                XCTAssertTrue(BoardOutcome.cellMatches(in:p,entries:entries,cell:i),"\(kind)")
            }
            XCTAssertTrue(BoardOutcome.isComplete(in:p,entries:entries,mazeEdges:[],movesMade:0),"\(kind)")
            let cell=try XCTUnwrap(p.givens.indices.first { p.givens[$0] == nil })
            entries[cell] = p.solution[cell] == 1 ? nil : 1
            XCTAssertFalse(BoardOutcome.cellMatches(in:p,entries:entries,cell:cell),"\(kind)")
            XCTAssertFalse(BoardOutcome.isComplete(in:p,entries:entries,mazeEdges:[],movesMade:0),"\(kind)")
            XCTAssertFalse(BoardOutcome.cellMatches(in:p,entries:entries,cell:-1))
            XCTAssertFalse(BoardOutcome.isComplete(in:p,entries:[],mazeEdges:[],movesMade:0))
        }
    }
    func testActualMazeRequiresLiteralNonemptySolvedEdges() throws {
        let p=PuzzleGenerator.generate(kind:.maze,difficulty:.easy,seed:721)
        XCTAssertTrue(PuzzleValidator.validate(p).isValid)
        let solved=MazePath.edges(in:MazePath.solution(in:p)),edge=try XCTUnwrap(solved.first)
        XCTAssertFalse(BoardOutcome.isComplete(in:p,entries:p.startEntries,mazeEdges:[],movesMade:0))
        XCTAssertFalse(BoardOutcome.isComplete(in:p,entries:p.startEntries,mazeEdges:solved.subtracting([edge]),movesMade:0))
        XCTAssertTrue(BoardOutcome.isComplete(in:p,entries:p.startEntries,mazeEdges:solved,movesMade:0))
        let extra=(0..<p.cellCount).lazy.flatMap { from in [MazeEdge(from,from+1),MazeEdge(from,from+p.size)] }.first { MazePath.isOpen($0,in:p) && !solved.contains($0) }
        if let extra { XCTAssertFalse(BoardOutcome.isComplete(in:p,entries:p.startEntries,mazeEdges:solved.union([extra]),movesMade:0)) }
    }
    func testActualHanoiMoveReplayAndExactMoveLimit() throws {
        let p=PuzzleGenerator.generate(kind:.towerOfHanoi,difficulty:.easy,seed:721)
        let limit=try XCTUnwrap(p.moveLimit)
        var entries=p.startEntries,count=0
        XCTAssertFalse(BoardOutcome.isComplete(in:p,entries:entries,mazeEdges:[],movesMade:count))
        while !BoardOutcome.isComplete(in:p,entries:entries,mazeEdges:[],movesMade:count) && count<limit {
            let move=try XCTUnwrap(MoveRules.nextMove(in:p,entries:entries,movesMade:count))
            entries=try XCTUnwrap(MoveRules.result(of:move,in:p,entries:entries));count += 1
        }
        XCTAssertGreaterThan(count,0); XCTAssertLessThanOrEqual(count,limit)
        XCTAssertTrue(BoardOutcome.isComplete(in:p,entries:entries,mazeEdges:[],movesMade:count))
        XCTAssertTrue(BoardOutcome.isComplete(in:p,entries:entries,mazeEdges:[],movesMade:limit))
        XCTAssertFalse(BoardOutcome.isComplete(in:p,entries:entries,mazeEdges:[],movesMade:limit+1)) // boundary only; no invented moves consumed
        XCTAssertFalse(BoardOutcome.isComplete(in:p,entries:entries,mazeEdges:[],movesMade:-1))
    }
}
