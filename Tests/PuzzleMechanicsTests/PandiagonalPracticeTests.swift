import XCTest
@testable import PuzzleMechanics

final class PandiagonalPracticeTests: XCTestCase {
    func testCommonCalibrationAndVersionedReplay() throws {
        for difficulty in PandiagonalPracticeGenerator.supportedDifficulties {
            var seen = Set<[Int?]>()
            for seed in UInt64(1)...64 {
                let puzzle = try XCTUnwrap(PandiagonalPracticeGenerator.generate(difficulty: difficulty, seed: seed))
                XCTAssertEqual(puzzle, PandiagonalPracticeGenerator.replay(recipeVersion: puzzle.recipeVersion, difficulty: difficulty, seed: seed))
                XCTAssertEqual(LogicalDifficultyCalibration.assessPandiagonal(
                    clues: puzzle.givens.map { $0 ?? 0 }, solution: puzzle.solution), difficulty)
                XCTAssertFalse(puzzle.isSolved(puzzle.givens))
                XCTAssertTrue(puzzle.conflicts(in: puzzle.givens).isEmpty)
                XCTAssertTrue(puzzle.isSolved(puzzle.solution.map(Optional.some)))
                seen.insert(puzzle.givens)
            }
            // Three and four clue boards can repeat across seeds now and then.
            XCTAssertGreaterThanOrEqual(seen.count, difficulty <= .easy ? 64 : 60)
        }
        XCTAssertNil(PandiagonalPracticeGenerator.generate(difficulty:.expert,seed:1))
        XCTAssertNil(PandiagonalPracticeGenerator.replay(recipeVersion:0,difficulty:.beginner,seed:1))
        XCTAssertNil(LogicalDifficultyCalibration.assessPandiagonal(clues:Array(repeating:0,count:16),solution:Array(repeating:1,count:16)))
        let p = try XCTUnwrap(PandiagonalPracticeGenerator.generate(difficulty:.beginner,seed:1))
        XCTAssertNil(LogicalDifficultyCalibration.assessPandiagonal(clues:p.givens.map{$0 ?? 0},solution:p.solution,operationLimit:0))
    }

    func testActualRuleConflictsAndGivenLocks() throws {
        let p=try XCTUnwrap(PandiagonalPracticeGenerator.generate(difficulty:.easy,seed:42))
        let given=try XCTUnwrap(p.givens.firstIndex{$0 != nil})
        let blank=try XCTUnwrap(p.givens.firstIndex{$0 == nil})
        var entries=p.givens
        entries[given]=nil
        XCTAssertTrue(p.conflicts(in:entries).contains(given))
        entries=p.givens;entries[blank]=p.givens[given]
        XCTAssertTrue(p.conflicts(in:entries).contains(blank))
        entries=p.givens;entries[blank]=17
        XCTAssertEqual(p.conflicts(in:entries),[blank])
        XCTAssertFalse(p.isSolved([1,2]))
        XCTAssertEqual(p.conflicts(in:[1,2]),Set(0..<16))
    }
}
