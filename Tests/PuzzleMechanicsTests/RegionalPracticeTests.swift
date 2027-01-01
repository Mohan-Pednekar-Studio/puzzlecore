import XCTest
@testable import PuzzleMechanics

final class RegionalPracticeTests: XCTestCase {
    func testTigerTrapPositionsAreReachableWithOneTrappingMove() throws {
        XCTAssertEqual(TigerTrap.initial.goats.reduce(0, +), 20)
        for level in TigerTrapGenerator.supportedDifficulties {
            let depth = try XCTUnwrap(TigerTrap.turns(for: level))
            for seed in UInt64(1)...8 {
                let candidate = try XCTUnwrap(TigerTrap.generate(seed: seed, band: level), "\(level) \(seed)")
                var position = TigerTrap.initial
                for (turn, move) in candidate.history.enumerated() {
                    if turn % 2 == 0 {
                        XCTAssertTrue(TigerTrap.goatMoves(position).contains(move))
                        position = TigerTrap.applyGoat(position, move)
                    } else {
                        XCTAssertTrue(TigerTrap.tigerMoves(position).contains(move))
                        position = TigerTrap.applyTiger(position, move)
                    }
                }
                XCTAssertEqual(position, candidate.position)
                XCTAssertFalse(TigerTrap.trapped(position))
                var winners = 0
                for move in TigerTrap.goatMoves(position) {
                    var budget = 1_000_000
                    if TigerTrap.forces(TigerTrap.applyGoat(position, move), turns: depth, budget: &budget) == true {
                        winners += 1
                    }
                }
                XCTAssertEqual(winners, 1)
            }
            var session = TigerTrapSession(puzzle: try XCTUnwrap(TigerTrapGenerator.generate(difficulty: level, seed: 42)))
            XCTAssertNil(session.play(from: -1, to: 0))
            while let move = session.hint { XCTAssertNotNil(session.play(from: move.from, to: move.to)) }
            XCTAssertEqual(session.status, .won)
        }
        XCTAssertNil(TigerTrapGenerator.generate(difficulty: .medium, seed: 1))
    }

    func testSeedCaptureTakesTheWholeRunOfSingles() {
        var seeds = [Int](repeating: 0, count: 12)
        seeds[0] = 3
        seeds[4] = 2
        let result = SeedCapture.apply(seeds, pit: 0)
        XCTAssertEqual(result.taken, 3)
        XCTAssertEqual(result.seeds.reduce(0, +), 2)
    }

    func testSeedCapturePositionsHaveOneWinningPit() throws {
        for level in SeedCaptureGenerator.supportedDifficulties {
            let depth = try XCTUnwrap(SeedCapture.turns(for: level))
            for seed in UInt64(1)...12 {
                let candidate = try XCTUnwrap(SeedCapture.generate(seed: seed, band: level), "\(level) \(seed)")
                var seeds = SeedCapture.initial
                for move in candidate.history {
                    XCTAssertTrue(SeedCapture.moves(seeds, side: move.side).contains(move.pit))
                    seeds = SeedCapture.apply(seeds, pit: move.pit).seeds
                }
                XCTAssertEqual(seeds, candidate.seeds)
                let puzzle = try XCTUnwrap(SeedCaptureGenerator.generate(difficulty: level, seed: seed))
                let start = SeedCaptureSession(puzzle: puzzle)
                XCTAssertEqual(start.legal.filter {
                    SeedCapture.forces(puzzle.seeds, pit: $0, turns: depth, need: puzzle.target)
                }.count, 1)
                var solved = start
                XCTAssertNil(solved.play(pit: 6))
                while let pit = solved.hint, solved.status == .playing { XCTAssertNotNil(solved.play(pit: pit)) }
                XCTAssertEqual(solved.status, .won)
            }
        }
    }

    func testRingMazeIsATreeWithOneWayIn() throws {
        for seed in UInt64(1)...32 {
            let puzzle = try XCTUnwrap(RingMazeGenerator.generate(difficulty: .beginner, seed: seed))
            XCTAssertEqual(puzzle, RingMazeGenerator.replay(recipeVersion: 1, difficulty: .beginner, seed: seed))
            XCTAssertEqual(puzzle.open.map(\.count).reduce(0, +), RingMaze.centre * 2)
            for (cell, open) in puzzle.open.enumerated() {
                for other in open {
                    XCTAssertTrue(RingMaze.neighbours(cell).contains(other))
                    XCTAssertTrue(puzzle.open[other].contains(cell))
                }
            }
            var session = RingMazeSession(puzzle: puzzle)
            var steps = 0
            while let next = session.hint, steps <= RingMaze.centre {
                XCTAssertTrue(session.move(to: next))
                steps += 1
            }
            XCTAssertTrue(session.solved)
        }
        XCTAssertNil(RingMazeGenerator.generate(difficulty: .easy, seed: 1))
    }
}
