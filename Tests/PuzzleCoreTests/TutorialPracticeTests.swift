@testable import PuzzleMechanics
import XCTest
@testable import PuzzleCore

final class TutorialPracticeTests: XCTestCase {
    func testPracticeUsesGeneratedSessionAndSeparateFreeHelp() throws {
        let puzzle = PuzzleGenerator.generate(kind: .latinSquare, difficulty: .beginner, seed: 260)
        let real = GameSession(puzzle: puzzle)
        var lesson = TutorialPractice(puzzle: puzzle)
        XCTAssertEqual(lesson.session, real)
        XCTAssertEqual(lesson.freePhotons, 2)
        XCTAssertTrue(lesson.apply(.hint))
        XCTAssertEqual(lesson.freePhotons, 1)
        XCTAssertFalse(lesson.apply(.hint))
        XCTAssertFalse(lesson.hintCells.isEmpty)
        XCTAssertTrue(lesson.apply(.deepenHint))
        XCTAssertEqual(lesson.freePhotons, 1)
        XCTAssertTrue(lesson.apply(.check))
        XCTAssertEqual(lesson.freePhotons, 0)
        XCTAssertFalse(lesson.apply(.check))
        XCTAssertFalse(lesson.isComplete)
        let cell = try XCTUnwrap(puzzle.givens.firstIndex(where: { $0 == nil }))
        XCTAssertTrue(lesson.apply(.set(cell: cell, value: puzzle.solution[cell])))
        XCTAssertTrue(lesson.isComplete)
        XCTAssertFalse(lesson.apply(.hint))
        XCTAssertEqual(real.entries, GameSession(puzzle: puzzle).entries)
        XCTAssertEqual(real.hintsUsed, 0)
        XCTAssertEqual(real.checksUsed, 0)
        XCTAssertNil(lesson.session.leagueAttempt)
        XCTAssertEqual(lesson.session.elapsed, 0)
        XCTAssertEqual(TutorialPractice(puzzle: puzzle).freePhotons, 2)
    }

    func testStarterProofReplaysActualGeneratedBoardAndRejectsIncompleteOrOversizedHistory() throws {
        let seed: UInt64 = 260
        var starter = TutorialPractice.initial(playerSeed: seed)
        XCTAssertNil(starter.completionProof)
        XCTAssertFalse(TutorialCompletionProof(actions: []).isValid(playerSeed: seed))
        XCTAssertTrue(starter.apply(.hint))
        XCTAssertTrue(starter.apply(.check))
        let cell = try XCTUnwrap(starter.session.puzzle.givens.firstIndex(where: { $0 == nil }))
        let value = starter.session.puzzle.solution[cell]
        XCTAssertTrue(starter.apply(.set(cell: cell, value: value)))
        let proof = try XCTUnwrap(starter.completionProof)
        XCTAssertTrue(proof.isValid(playerSeed: seed))
        XCTAssertFalse(TutorialCompletionProof(actions: Array(proof.actions.dropLast())).isValid(playerSeed: seed))
        XCTAssertFalse(TutorialCompletionProof(actions: Array(repeating: .hint, count: 513)).isValid(playerSeed: seed))
    }

    func testUnrelatedCorrectEditDoesNotDismissAnUncorrectedMistake() throws {
        var lesson = TutorialPractice.initial(playerSeed: 260)
        let puzzle = lesson.session.puzzle
        let cells = Array(puzzle.givens.indices.filter { puzzle.givens[$0] == nil }.prefix(2))
        XCTAssertEqual(cells.count, 2)
        let wrong = try XCTUnwrap(puzzle.symbols.first { $0 != puzzle.solution[cells[0]] })
        XCTAssertTrue(lesson.apply(.hint))
        XCTAssertTrue(lesson.apply(.set(cell: cells[0], value: wrong)))
        XCTAssertTrue(lesson.apply(.check))
        XCTAssertNotNil(lesson.currentCheckFinding)
        XCTAssertTrue(lesson.apply(.set(cell: cells[1], value: puzzle.solution[cells[1]])))
        XCTAssertFalse(lesson.session.checkIsOpen)
        XCTAssertNotNil(lesson.currentCheckFinding)
        XCTAssertFalse(lesson.isComplete)
        XCTAssertNil(lesson.completionProof)
        XCTAssertTrue(lesson.apply(.set(cell: cells[0], value: puzzle.solution[cells[0]])))
        XCTAssertNil(lesson.currentCheckFinding)
        XCTAssertTrue(lesson.isComplete)
        XCTAssertTrue(try XCTUnwrap(lesson.completionProof).isValid(playerSeed: 260))
    }

    func testOnePaintStrokeIsOneUndoGroup() {
        let puzzle = PuzzleGenerator.generate(kind: .nonogram, difficulty: .beginner, seed: 260)
        var lesson = TutorialPractice(puzzle: puzzle)
        let before = lesson.session.entries
        let cells = Array(puzzle.givens.indices.filter { puzzle.givens[$0] == nil }.prefix(3))
        XCTAssertEqual(cells.count, 3)
        XCTAssertTrue(lesson.apply(.paint(cells: cells, value: 1)))
        XCTAssertTrue(cells.allSatisfy { lesson.session.entries[$0] == 1 })
        XCTAssertTrue(lesson.apply(.undo))
        XCTAssertEqual(lesson.session.entries, before)
    }

    func testCoreRefillPreservesBothVaultsAndRetainedBalance() {
        let date = Date(timeIntervalSince1970: 260)
        for plan in [TokenPlan.standard, .infinity] {
            let bank = TokenBank(stored: 1, since: date, plan: plan, purchased: 15, earned: 8, leagueBonus: 3)
            let full = bank.refilledForInitialTutorial(at: date)
            XCTAssertEqual(full.stored, full.capacity)
            XCTAssertEqual(full.purchased, 15)
            XCTAssertEqual(full.earned, 8)
            XCTAssertEqual(full.plan, plan)
            XCTAssertEqual(full.leagueBonus, 3)
            XCTAssertEqual(full.refilledForInitialTutorial(at: date), full)
        }
        let retained = TokenBank(stored: 30, since: date, plan: .standard, purchased: 15, earned: 8)
        XCTAssertEqual(retained.refilledForInitialTutorial(at: date), retained)
    }
}
