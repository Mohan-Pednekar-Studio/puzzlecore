import XCTest
@testable import PuzzleMechanics

/// Medium (three turns) for the tactical families and Medium and Hard for the
/// pandiagonal square. Wins are checked by exhaustive play through the public
/// sessions, so the deterministic defender's replies are part of the proof.
final class MorePracticeBandsTests: XCTestCase {
    private func huntWins(_ s: HuntPracticeSession) -> Bool {
        for move in s.legalMoves {
            guard let from = move.from else { continue }
            var next = s
            guard let t = next.play(from: from, to: move.to) else { continue }
            if t.status == .won || (t.status == .playing && huntWins(next)) { return true }
        }
        return false
    }
    private func millWins(_ s: MillPlacementSession) -> Bool {
        for point in s.legal {
            var next = s
            guard let t = next.play(point: point) else { continue }
            if t.status == .won || (t.status == .playing && millWins(next)) { return true }
        }
        return false
    }
    private func relayWins(_ s: RelaySowingPracticeSession) -> Bool {
        for pit in s.legalPits {
            var next = s
            guard let t = next.play(pit: pit) else { continue }
            if t.status == .won || (t.status == .playing && relayWins(next)) { return true }
        }
        return false
    }

    func testHuntMediumHasOneWinningOpeningThatNeedsThreeTurns() throws {
        for seed in UInt64(1)...16 {
            let puzzle = try XCTUnwrap(HuntPracticeGenerator.generate(difficulty: .medium, seed: seed), "seed \(seed)")
            XCTAssertEqual(puzzle, HuntPracticeGenerator.replay(recipeVersion: puzzle.recipeVersion, difficulty: .medium, seed: seed))
            let start = HuntPracticeSession(puzzle: puzzle)
            XCTAssertEqual(start.remainingHunterTurns, 3)
            var winning = 0
            for move in start.legalMoves {
                var next = start
                let t = try XCTUnwrap(next.play(from: try XCTUnwrap(move.from), to: move.to))
                XCTAssertNotEqual(t.status, .won)
                if t.status == .playing && huntWins(next) { winning += 1 }
            }
            XCTAssertEqual(winning, 1, "seed \(seed)")
        }
    }

    func testMillMediumHasOneWinningOpeningThatNeedsThreePlacements() throws {
        for seed in UInt64(1)...32 {
            let puzzle = try XCTUnwrap(MillPlacementGenerator.generate(difficulty: .medium, seed: seed), "seed \(seed)")
            XCTAssertEqual(puzzle, MillPlacementGenerator.replay(recipeVersion: puzzle.recipeVersion, difficulty: .medium, seed: seed))
            let start = MillPlacementSession(puzzle: puzzle)
            XCTAssertEqual(start.remaining, 3)
            var winning = 0
            for point in start.legal {
                var next = start
                let t = try XCTUnwrap(next.play(point: point))
                XCTAssertNotEqual(t.status, .won)
                if t.status == .playing && millWins(next) { winning += 1 }
            }
            XCTAssertEqual(winning, 1, "seed \(seed)")
        }
    }

    func testRelayMediumHasOneWinningOpeningThatNeedsThreeTurns() throws {
        for seed in UInt64(1)...32 {
            let puzzle = try XCTUnwrap(RelaySowingPracticeGenerator.generate(difficulty: .medium, seed: seed), "seed \(seed)")
            XCTAssertEqual(puzzle, RelaySowingPracticeGenerator.replay(recipeVersion: puzzle.recipeVersion, difficulty: .medium, seed: seed))
            let start = RelaySowingPracticeSession(puzzle: puzzle)
            XCTAssertEqual(start.turnsRemaining, 3)
            var winning = 0
            for pit in start.legalPits {
                var next = start
                let t = try XCTUnwrap(next.play(pit: pit))
                XCTAssertNotEqual(t.status, .won)
                if t.status == .playing && relayWins(next) { winning += 1 }
            }
            XCTAssertEqual(winning, 1, "seed \(seed)")
        }
    }

    func testPandiagonalOffersFourProvedBands() {
        XCTAssertEqual(PandiagonalPracticeGenerator.supportedDifficulties, [.beginner, .easy, .medium, .hard])
    }

    func testNeutralWireAdmitsAllQualifiedTacticalBands() {
        XCTAssertEqual(PracticeWireV2.Family.relaySowing.supportedDifficulties, [.beginner, .easy, .medium])
        XCTAssertEqual(PracticeWireV2.Family.millPlacement.supportedDifficulties, [.beginner, .easy, .medium])
    }
}
