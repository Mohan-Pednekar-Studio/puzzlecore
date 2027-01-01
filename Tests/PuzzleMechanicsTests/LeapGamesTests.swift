import XCTest
@testable import PuzzleMechanics

final class LeapGamesTests: XCTestCase {
    private let levels: [Difficulty] = [.beginner, .easy, .medium]
    private func bits(_ points: [Int]) -> UInt64 { points.reduce(0) { $0 | (1 << UInt64($1)) } }

    func testBoardShapesAndSetups() {
        let shapes: [(game: LeapGame, points: Int, edges: Int, stones: Int)] =
            [(.pretwa, 19, 36, 9), (.dashGuti, 21, 32, 10), (.terhuchu, 25, 56, 10)]
        for shape in shapes {
            let adjacent = shape.game.rules.adjacent
            XCTAssertEqual(adjacent.count, shape.points, "\(shape.game)")
            XCTAssertEqual(shape.game.points.count, shape.points)
            XCTAssertEqual(adjacent.map(\.count).reduce(0, +), shape.edges * 2, "\(shape.game)")
            XCTAssertEqual(shape.game.initial.mover.nonzeroBitCount, shape.stones)
            XCTAssertEqual(shape.game.initial.other.nonzeroBitCount, shape.stones)
            XCTAssertEqual(shape.game.initial.mover & shape.game.initial.other, 0)
        }
    }

    func testPretwaLeapsRunAlongDiametersAndCircles() {
        let rules = LeapGame.pretwa.rules
        func at(_ ring: Int, _ spoke: Int) -> Int { 1 + (ring - 1) * 6 + spoke }
        let through = LeapCapture.Board(mover: bits([at(1, 0)]), other: bits([0]))
        XCTAssertEqual(rules.captures(through, from: at(1, 0)).map(\.to), [at(1, 3)])
        let round = LeapCapture.Board(mover: bits([at(2, 5)]), other: bits([at(2, 0)]))
        XCTAssertEqual(rules.captures(round, from: at(2, 5)).map(\.to), [at(2, 1)])
        // A capture is compulsory and continues with the same stone.
        let twice = LeapCapture.Board(mover: bits([at(3, 0), at(1, 2)]), other: bits([at(3, 1), at(3, 3)]))
        let turns = rules.turns(twice)
        XCTAssertEqual(turns.count, 1)
        XCTAssertEqual(turns[0].hops.map(\.to), [at(3, 2), at(3, 4)])
        XCTAssertEqual(turns[0].board.other, 0)
    }

    func testTerhuchuLeapsAreOptionalAndDoNotContinue() {
        let board = LeapCapture.Board(mover: bits([0]), other: bits([1, 3]))
        let turns = LeapGame.terhuchu.rules.turns(board)
        XCTAssertTrue(turns.contains { $0.hops.map(\.to) == [2] })
        XCTAssertTrue(turns.contains { $0.hops.first?.over == nil })
        XCTAssertTrue(turns.allSatisfy { $0.hops.count == 1 })
    }

    /// Plain minimax over complete turns, with no budget or shortcuts.
    private func forced(_ rules: LeapCapture, _ board: LeapCapture.Board, turns: Int) -> Bool {
        if rules.won(board) { return true }
        guard turns > 1 else { return false }
        return rules.turns(board.swapped).allSatisfy { reply in
            !rules.won(reply.board)
                && rules.turns(reply.board.swapped).contains { forced(rules, $0.board, turns: turns - 1) }
        }
    }

    func testGeneratedBoardsAreReachableAndHaveOneWinningTurn() throws {
        for game in LeapGame.allCases {
            for level in levels {
                let depth = try XCTUnwrap(LeapGame.turns(for: level))
                let rules = game.rules
                var unique = Set<LeapCapture.Board>()
                for seed in UInt64(1)...12 {
                    let candidate = try XCTUnwrap(game.candidate(seed: seed, band: level), "\(game) \(level) \(seed)")
                    var board = game.initial
                    for turn in candidate.history {
                        XCTAssertTrue(rules.turns(board).contains(turn))
                        board = turn.board.swapped
                    }
                    XCTAssertEqual(board, candidate.board)
                    let choices = rules.turns(board)
                    XCTAssertGreaterThan(choices.count, depth == 1 ? 1 : 2)
                    XCTAssertEqual(choices.filter { forced(rules, $0.board, turns: depth) }.count, 1)
                    if depth > 1 {
                        XCTAssertFalse(choices.contains { forced(rules, $0.board, turns: depth - 1) })
                    }
                    unique.insert(board)
                }
                XCTAssertGreaterThan(unique.count, 6, "\(game) \(level)")
            }
        }
    }

    func testHintsWinAndOnlyTheRightTurnCan() throws {
        for game in LeapGame.allCases {
            for level in levels {
                let puzzle = try XCTUnwrap(LeapGenerator.generate(game: game, difficulty: level, seed: 42))
                XCTAssertEqual(puzzle, LeapGenerator.replay(game: game, recipeVersion: puzzle.recipeVersion,
                                                            difficulty: level, seed: 42))
                XCTAssertNil(LeapGenerator.replay(game: game, recipeVersion: 0, difficulty: level, seed: 42))
                let start = LeapSession(puzzle: puzzle)
                XCTAssertEqual(start.player, puzzle.player)

                var solved = start
                XCTAssertNil(solved.play(from: -1, to: 0))
                while let hop = solved.hint { XCTAssertNotNil(solved.play(from: hop.from, to: hop.to)) }
                XCTAssertEqual(solved.status, .won, "\(game) \(level)")

                let root = LeapCapture.Board(mover: bits(puzzle.player), other: bits(puzzle.defender))
                var winning = 0
                for turn in game.rules.turns(root) {
                    var session = start
                    for hop in turn.hops { XCTAssertNotNil(session.play(from: hop.from, to: hop.to)) }
                    if session.status == .won || session.hint != nil { winning += 1 }
                }
                XCTAssertEqual(winning, 1, "\(game) \(level)")
            }
        }
    }

    func testUnsupportedLevelsAreRefused() {
        XCTAssertNil(LeapGenerator.generate(game: .pretwa, difficulty: .hard, seed: 1))
        XCTAssertNil(LeapGenerator.generate(game: .dashGuti, difficulty: .expert, seed: 1))
    }
}
