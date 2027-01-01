import XCTest
@testable import PuzzleMechanics

final class PretwaTests: XCTestCase {
    private let levels: [Difficulty] = [.beginner, .easy, .medium]
    private func bits(_ points: [Int]) -> UInt64 { points.reduce(0) { $0 | (1 << UInt64($1)) } }
    private func at(_ ring: Int, _ spoke: Int) -> Int { Pretwa.point(ring: ring, spoke: spoke) }

    func testBoardShapeAndSetup() {
        let adjacent = Pretwa.rules.adjacent
        XCTAssertEqual(adjacent.count, 19)
        XCTAssertEqual(adjacent[0], (0..<6).map { at(1, $0) })
        XCTAssertEqual(PretwaGenerator.links.count, 36)
        XCTAssertEqual(Pretwa.initial.mover.nonzeroBitCount, 9)
        XCTAssertEqual(Pretwa.initial.other.nonzeroBitCount, 9)
        XCTAssertEqual(Pretwa.initial.mover & Pretwa.initial.other, 0)
        XCTAssertEqual((Pretwa.initial.mover | Pretwa.initial.other) & 1, 0)
    }

    func testLeapsRunAlongDiametersAndCircles() {
        let through = LeapCapture.Board(mover: bits([at(1, 0)]), other: bits([0]))
        XCTAssertEqual(Pretwa.rules.captures(through, from: at(1, 0)).map(\.to), [at(1, 3)])
        let round = LeapCapture.Board(mover: bits([at(2, 5)]), other: bits([at(2, 0)]))
        XCTAssertEqual(Pretwa.rules.captures(round, from: at(2, 5)).map(\.to), [at(2, 1)])
        // A capture is compulsory and continues with the same stone.
        let twice = LeapCapture.Board(mover: bits([at(3, 0), at(1, 2)]), other: bits([at(3, 1), at(3, 3)]))
        let turns = Pretwa.rules.turns(twice)
        XCTAssertEqual(turns.count, 1)
        XCTAssertEqual(turns[0].hops.map(\.to), [at(3, 2), at(3, 4)])
        XCTAssertEqual(turns[0].board.other, 0)
    }

    /// Plain minimax over complete turns, with no budget or shortcuts.
    private func forced(_ board: LeapCapture.Board, turns: Int) -> Bool {
        if Pretwa.rules.won(board) { return true }
        guard turns > 1 else { return false }
        return Pretwa.rules.turns(board.swapped).allSatisfy { reply in
            !Pretwa.rules.won(reply.board)
                && Pretwa.rules.turns(reply.board.swapped).contains { forced($0.board, turns: turns - 1) }
        }
    }

    func testGeneratedBoardsAreReachableAndHaveOneWinningTurn() throws {
        for level in levels {
            let depth = try XCTUnwrap(Pretwa.turns(for: level))
            var unique = Set<LeapCapture.Board>()
            for seed in UInt64(1)...24 {
                let candidate = try XCTUnwrap(Pretwa.generate(seed: seed, band: level), "seed \(seed) \(level)")
                var board = Pretwa.initial
                for turn in candidate.history {
                    XCTAssertTrue(Pretwa.rules.turns(board).contains(turn))
                    board = turn.board.swapped
                }
                XCTAssertEqual(board, candidate.board)
                let choices = Pretwa.rules.turns(board)
                XCTAssertGreaterThan(choices.count, depth == 1 ? 1 : 2)
                XCTAssertEqual(choices.filter { forced($0.board, turns: depth) }.count, 1)
                if depth > 1 {
                    XCTAssertFalse(choices.contains { forced($0.board, turns: depth - 1) })
                }
                unique.insert(board)
            }
            XCTAssertGreaterThan(unique.count, 16)
        }
    }

    /// Plays hops until the turn ends, returning the last transition.
    private func take(_ turn: LeapCapture.Turn, in session: inout PretwaSession) throws -> PretwaSession.Transition {
        var last: PretwaSession.Transition?
        for hop in turn.hops { last = try XCTUnwrap(session.play(from: hop.from, to: hop.to)) }
        return try XCTUnwrap(last)
    }

    private func solvable(_ session: PretwaSession) -> Bool {
        if session.status != .playing { return session.status == .won }
        return session.legal.contains { hop in
            var next = session
            return next.play(from: hop.from, to: hop.to) != nil && solvable(next)
        }
    }

    func testPublicReplayAndOnlyTheRightTurnCanWin() throws {
        for level in levels {
            let puzzle = try XCTUnwrap(PretwaGenerator.generate(difficulty: level, seed: 42))
            XCTAssertEqual(puzzle, PretwaGenerator.replay(recipeVersion: puzzle.recipeVersion, difficulty: level, seed: 42))
            XCTAssertNil(PretwaGenerator.replay(recipeVersion: 0, difficulty: level, seed: 42))
            let start = PretwaSession(puzzle: puzzle)
            XCTAssertEqual(start.player, puzzle.player)
            let root = LeapCapture.Board(mover: bits(puzzle.player), other: bits(puzzle.defender))
            var solving = 0
            for turn in Pretwa.rules.turns(root) {
                var session = start
                XCTAssertNil(session.play(from: -1, to: 0))
                let transition = try take(turn, in: &session)
                if solvable(session) {
                    solving += 1
                } else if transition.status == .failed {
                    XCTAssertTrue(session.legal.isEmpty)
                }
            }
            XCTAssertEqual(solving, 1)
            XCTAssertTrue(solvable(start))
        }
    }

    func testUnsupportedLevelsAreRefused() {
        XCTAssertNil(PretwaGenerator.generate(difficulty: .hard, seed: 1))
        XCTAssertNil(PretwaGenerator.generate(difficulty: .expert, seed: 1))
    }
}
