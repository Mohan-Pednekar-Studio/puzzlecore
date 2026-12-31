import XCTest
@testable import PuzzleMechanics

final class NumberPyramidTests: XCTestCase {
    /// Independent brute force over every base of digits, not the rank test.
    private func solutions(_ givens: [Int?]) -> Int {
        var count = 0
        for code in 0..<59_049 {
            var values = [Int](repeating: 0, count: 15)
            var rest = code
            for stone in 10..<15 {
                values[stone] = rest % 9 + 1
                rest /= 9
            }
            for row in stride(from: 3, through: 0, by: -1) {
                for column in 0...row {
                    let top = row * (row + 1) / 2 + column
                    values[top] = values[top + row + 1] + values[top + row + 2]
                }
            }
            if zip(givens, values).allSatisfy({ $0 == nil || $0 == $1 }) { count += 1 }
        }
        return count
    }

    private func finishesByPlainSums(_ givens: [Int?]) -> Bool {
        NumberPyramidGenerator.closure(Set(givens.indices.filter { givens[$0] != nil })).count == 15
    }

    func testBothBandsAreUniqueReplayableAndDifferInReasoning() throws {
        for difficulty in NumberPyramidGenerator.supportedDifficulties {
            for seed in UInt64(1)...40 {
                let puzzle = try XCTUnwrap(NumberPyramidGenerator.generate(difficulty: difficulty, seed: seed), "\(difficulty) \(seed)")
                XCTAssertEqual(puzzle.givens.count, 15)
                XCTAssertTrue(puzzle.isSolved(puzzle.solution.map(Optional.some)))
                XCTAssertEqual(puzzle.givens.compactMap { $0 }.count, 5)
                XCTAssertEqual(finishesByPlainSums(puzzle.givens), difficulty == .beginner)
                XCTAssertEqual(puzzle, NumberPyramidGenerator.replay(recipeVersion: 1, difficulty: difficulty, seed: seed))
                if seed <= 3 { XCTAssertEqual(solutions(puzzle.givens), 1) }
            }
        }
    }

    func testRulesDecideSolvedAndConflicts() throws {
        let puzzle = try XCTUnwrap(NumberPyramidGenerator.generate(difficulty: .beginner, seed: 7))
        var entries = puzzle.givens
        XCTAssertFalse(puzzle.isSolved(entries))
        var changed = true
        while changed {
            changed = false
            for sum in NumberPyramidGenerator.sums where sum.filter({ entries[$0] == nil }).count == 1 {
                let top = sum[0], left = sum[1], right = sum[2]
                if entries[top] == nil { entries[top] = entries[left]! + entries[right]! }
                else if entries[left] == nil { entries[left] = entries[top]! - entries[right]! }
                else { entries[right] = entries[top]! - entries[left]! }
                changed = true
            }
        }
        XCTAssertTrue(puzzle.isSolved(entries))
        XCTAssertTrue(puzzle.conflicts(entries).isEmpty)
        let open = try XCTUnwrap(puzzle.givens.firstIndex(of: nil))
        entries[open]! += 1
        XCTAssertFalse(puzzle.isSolved(entries))
        XCTAssertTrue(puzzle.conflicts(entries).contains(open))
    }

    func testUnsupportedBandsAndVersionsFailClosed() {
        XCTAssertNil(NumberPyramidGenerator.generate(difficulty: .medium, seed: 1))
        XCTAssertNil(NumberPyramidGenerator.replay(recipeVersion: 2, difficulty: .beginner, seed: 1))
    }
}
