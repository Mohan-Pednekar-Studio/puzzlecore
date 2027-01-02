import XCTest
@testable import PuzzleMechanics

final class ClueLoopFenceTests: XCTestCase {
    private func mask(_ ids: [Int]) -> UInt32 { ids.reduce(0) { $0 | UInt32(1) << $1 } }

    func testStableLiteralGeometryAndRuleRejections() {
        XCTAssertEqual(ClueLoopFence.edges.count, 24)
        XCTAssertEqual(ClueLoopFence.cells.count, 9)
        XCTAssertEqual(ClueLoopFence.edges.map(\.id), Array(0..<24))
        XCTAssertEqual(ClueLoopFence.cells[0].edges, [0, 13, 3, 12])
        XCTAssertEqual(ClueLoopFence.cells[8].edges, [8, 23, 11, 22])
        for edge in ClueLoopFence.edges {
            let diff = edge.to - edge.from
            XCTAssertTrue(diff == 1 || diff == ClueLoopFence.vertexColumns)
            if diff == 1 { XCTAssertEqual(edge.from / 4, edge.to / 4) }
        }
        let first = mask(ClueLoopFence.cells[0].edges)
        let last = mask(ClueLoopFence.cells[8].edges)
        XCTAssertTrue(ClueLoopFence.isSimpleCycle(first))
        XCTAssertFalse(ClueLoopFence.isSimpleCycle(0))
        XCTAssertFalse(ClueLoopFence.isSimpleCycle(first | last))
        XCTAssertFalse(ClueLoopFence.isSimpleCycle(first | (1 << 1)))
        XCTAssertFalse(ClueLoopFence.isSimpleCycle(first & ~(1 << 0)))
        XCTAssertFalse(ClueLoopFence.isSimpleCycle(first | (1 << 24)))
        XCTAssertTrue(ClueLoopFence.isSimpleCycle(first ^ mask(ClueLoopFence.cells[1].edges)))
        XCTAssertFalse(ClueLoopFence.isSimpleCycle(first ^ mask(ClueLoopFence.cells[4].edges)))
    }

    func testQualifiedBandsUniqueActualDeductionAndReplay() throws {
        var identities = Set<String>()
        for difficulty in ClueLoopFence.supportedDifficulties {
            for seed in (0..<64).map(UInt64.init) + [314, UInt64.max] {
                let puzzle = try XCTUnwrap(ClueLoopFence.generate(difficulty: difficulty, seed: seed),
                                           "seed \(seed), \(difficulty)")
                XCTAssertEqual(puzzle, ClueLoopFence.replay(recipeVersion: 1, difficulty: difficulty, seed: seed))
                XCTAssertEqual(ClueLoopFence.classify(puzzle.clues, puzzle.fixed), difficulty)
                let matches = ClueLoopFence.matches(puzzle.clues, puzzle.fixed)
                XCTAssertEqual(matches.count, 1)
                let answer = ClueLoopFence.marks(try XCTUnwrap(matches.first))
                XCTAssertEqual(ClueLoopFence.deduce(puzzle.fixed, clues: puzzle.clues, combined: true), answer)
                if difficulty == .easy {
                    XCTAssertNotEqual(ClueLoopFence.deduce(puzzle.fixed, clues: puzzle.clues, combined: false), answer)
                }
                XCTAssertTrue(puzzle.isSolved(answer))
                XCTAssertFalse(puzzle.isSolved(puzzle.fixed))
                XCTAssertNil(ClueLoopFence.deduce(puzzle.fixed, clues: puzzle.clues, combined: true, operationLimit: 1))
                identities.insert(String(describing: puzzle.clues) + String(describing: puzzle.fixed))
            }
        }
        XCTAssertGreaterThanOrEqual(identities.count, 100)
        XCTAssertNil(ClueLoopFence.generate(difficulty: .medium, seed: 1))
        XCTAssertNil(ClueLoopFence.replay(recipeVersion: 2, difficulty: .beginner, seed: 1))
    }

    func testImmutableRecipeAnchors() throws {
        let anchors: [(Difficulty, UInt64, String, String)] = [
            (.beginner, 1, "-0010-41-", "000000200001000000000000"),
            (.beginner, 42, "1312---13", "000000000020122000010000"),
            (.beginner, 314, "12-321123", "000000000000100000020100"),
            (.easy, 1, "2232-1231", "000000000000000002000000"),
            (.easy, 42, "1-2-3-3-2", "000000001000000000020010"),
            (.easy, 314, "2221123-3", "000000000002000000100200")
        ]
        for (difficulty, seed, clues, fixed) in anchors {
            let puzzle = try XCTUnwrap(ClueLoopFence.replay(recipeVersion: 1, difficulty: difficulty, seed: seed))
            XCTAssertEqual(puzzle.clues.map { $0.map(String.init) ?? "-" }.joined(), clues)
            XCTAssertEqual(puzzle.fixed.map { String($0.rawValue + 1) }.joined(), fixed)
        }
    }

    func testActualSolveUndoRestartAndInputOnlyRestore() throws {
        let puzzle = try XCTUnwrap(ClueLoopFence.generate(difficulty: .beginner, seed: 42))
        let answer = ClueLoopFence.marks(try XCTUnwrap(ClueLoopFence.matches(puzzle.clues, puzzle.fixed).first))
        var session = ClueLoopSession(puzzle: puzzle)
        let editable = try XCTUnwrap(puzzle.fixed.indices.first(where: { puzzle.fixed[$0] == .unset }))
        let opposite: ClueLoopMark = answer[editable] == .selected ? .excluded : .selected
        XCTAssertTrue(session.apply(.init(edge: editable, mark: opposite)))
        XCTAssertFalse(session.apply(.init(edge: editable, mark: opposite)))
        XCTAssertFalse(session.apply(.init(edge: -1, mark: .selected)))
        XCTAssertFalse(session.apply(.init(edge: 24, mark: .selected)))
        if let fixed = puzzle.fixed.indices.first(where: { puzzle.fixed[$0] != .unset }) {
            XCTAssertFalse(session.apply(.init(edge: fixed, mark: .unset)))
        }
        let bytes = try JSONEncoder().encode(session.record)
        let decoded = try JSONDecoder().decode(ClueLoopRecord.self, from: bytes)
        var restored = try XCTUnwrap(ClueLoopSession.restore(decoded))
        XCTAssertEqual(restored.marks, session.marks)
        XCTAssertTrue(restored.undo())
        XCTAssertEqual(restored.marks, puzzle.fixed)
        for id in answer.indices where answer[id] == .selected && restored.marks[id] == .unset {
            XCTAssertTrue(restored.apply(.init(edge: id, mark: .selected)))
        }
        XCTAssertTrue(restored.isSolved)
        XCTAssertEqual(ClueLoopSession.restore(restored.record)?.marks, restored.marks)
        XCTAssertFalse(restored.apply(.init(edge: editable, mark: opposite)))
        XCTAssertTrue(restored.undo())
        XCTAssertFalse(restored.isSolved)
        restored.restart()
        XCTAssertEqual(restored.marks, puzzle.fixed)
        XCTAssertTrue(restored.inputs.isEmpty)
        XCTAssertNil(ClueLoopSession.restore(.init(recipeVersion: 1, difficulty: .beginner, seed: 42,
                                                  inputs: [.init(edge: 999, mark: .selected)])))
        XCTAssertNil(ClueLoopSession.restore(.init(recipeVersion: 99, difficulty: .beginner, seed: 42, inputs: [])))
        XCTAssertFalse(puzzle.isSolved([]))
        XCTAssertTrue(ClueLoopFence.matches([99], puzzle.fixed).isEmpty)
        XCTAssertTrue(ClueLoopFence.matches(puzzle.clues, []).isEmpty)
        XCTAssertNil(ClueLoopFence.deduce([], clues: puzzle.clues, combined: true))
        XCTAssertTrue(ClueLoopFence.matches(Array(repeating: nil, count: 9),
                                              Array(repeating: .unset, count: 24)).count > 1)
    }
}
