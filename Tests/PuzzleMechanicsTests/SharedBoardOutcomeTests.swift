import XCTest
import PuzzleMechanics

final class SharedBoardOutcomeTests:XCTestCase {
    func testPublicOutcomeUsesSameGeneratedBoardAcrossAllKinds() throws {
        for kind in PuzzleKind.allCases {
            guard let band=CalibratedPuzzleGenerator.availableDifficulties(for:kind).first else { continue }
            let p=try XCTUnwrap(CalibratedPuzzleGenerator.generate(kind:kind,difficulty:band,seed:20270102),"\(kind)")
            if kind == .maze {
                let edges=MazePath.edges(in:MazePath.solution(in:p))
                XCTAssertFalse(BoardOutcome.isComplete(in:p,entries:p.startEntries,mazeEdges:[],movesMade:0))
                XCTAssertTrue(BoardOutcome.isComplete(in:p,entries:p.startEntries,mazeEdges:edges,movesMade:0))
                continue
            }
            let exact=p.solution.map(Optional.some)
            XCTAssertTrue(BoardOutcome.isComplete(in:p,entries:exact,mazeEdges:[],movesMade:0),"\(kind)")
            if [.nonogram,.queens,.lightUp,.loneNumbers,.mineLogic].contains(kind){
                let marked=p.solution.indices.map { p.givens[$0] ?? (p.solution[$0]==1 ? 1 : nil) }
                XCTAssertTrue(BoardOutcome.isComplete(in:p,entries:marked,mazeEdges:[],movesMade:0))
            }
            if let limit=p.moveLimit {
                XCTAssertFalse(BoardOutcome.isComplete(in:p,entries:exact,mazeEdges:[],movesMade:limit+1))
            }
            XCTAssertFalse(BoardOutcome.isComplete(in:p,entries:[],mazeEdges:[],movesMade:0))
            XCTAssertFalse(BoardOutcome.cellMatches(in:p,entries:exact,cell:-1))
            XCTAssertFalse(BoardOutcome.cellMatches(in:p,entries:exact,cell:exact.count))
        }
    }
}
