import XCTest
@testable import PuzzleCore
@testable import PuzzleMechanics

final class BoardOutcomeCompatibilityTests: XCTestCase {
    private func oldCell(_ p:Puzzle,_ entries:[Int?],_ i:Int)->Bool {
        if [.nonogram,.maze,.queens,.lightUp,.loneNumbers].contains(p.kind) { return (entries[i] == 1) == (p.solution[i] == 1) }
        return entries[i] == p.solution[i]
    }
    private func oldOutcome(_ game:GameSession)->Bool {
        let p=game.puzzle
        if p.kind == .maze {
            let solution=MazePath.edges(in:MazePath.solution(in:p))
            return !solution.isEmpty && game.mazeEdges == solution
        }
        return (0..<p.cellCount).allSatisfy { game.isGiven($0) || oldCell(p,game.entries,$0) }
            && (p.moveLimit.map { game.movesMade <= $0 } ?? true)
    }
    func testActualRepresentativeStartAndSolvedSessionsMatchFormerOutcomeAcrossAllReleasedKinds() throws {
        let kinds=PuzzleKind.releasedKindsV1
        XCTAssertEqual(kinds.count,23)
        for kind in kinds {
            let p=PuzzleGenerator.generate(kind:kind,difficulty:.easy,seed:721)
            XCTAssertTrue(PuzzleValidator.validate(p).isValid,"\(kind)")
            // The legacy helper genuinely applies grid entries, maze stroke or
            // every legal mechanical move; it does not assign completed state.
            let empty=GameSession(puzzle:p), solved=GameSession.finished(p)
            XCTAssertTrue(solved.completed,"\(kind) genuinely solved")
            for game in [empty,solved] {
                for cell in game.entries.indices { XCTAssertEqual(game.cellIsCorrect(cell),oldCell(p,game.entries,cell),"\(kind) \(cell)") }
                XCTAssertEqual(BoardOutcome.isComplete(in:p,entries:game.entries,mazeEdges:game.mazeEdges,movesMade:game.movesMade),oldOutcome(game),"\(kind)")
                if game.completed { XCTAssertTrue(oldOutcome(game),"\(kind)") }
            }
        }
    }
}
