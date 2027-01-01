#if !os(WASI)
import Foundation
import XCTest
@testable import PuzzleMechanics

final class AcceptedNumericPuzzleMemoTests: XCTestCase {
    func testBoundedExactKeysAndRecentlyUsedEviction() throws {
        let memo = AcceptedNumericPuzzleMemo(capacity: 2)
        let first = try XCTUnwrap(CalibratedPuzzleGenerator.generate(kind: .sumCages, difficulty: .beginner, seed: 1))
        let second = try XCTUnwrap(CalibratedPuzzleGenerator.generate(kind: .sumCages, difficulty: .beginner, seed: 3))
        let third = try XCTUnwrap(CalibratedPuzzleGenerator.generate(kind: .sumCages, difficulty: .easy, seed: 3))
        XCTAssertNotEqual(third.seed, 3)
        memo.remember(first); memo.remember(second)
        XCTAssertEqual(memo.lookup(kind: .sumCages, band: .beginner, seed: first.seed)?.givens, first.givens)
        memo.remember(third)
        XCTAssertNil(memo.lookup(kind: .sumCages, band: .beginner, seed: second.seed))
        XCTAssertNil(memo.lookup(kind: .sumCages, band: .easy, seed: 3), "Unaccepted root is never a replay key")
        XCTAssertNil(memo.lookup(kind: .jigsawSudoku, band: .beginner, seed: first.seed))
        XCTAssertNil(memo.lookup(kind: .sumCages, band: .easy, seed: first.seed))
        XCTAssertEqual(memo.lookup(kind: .sumCages, band: .easy, seed: third.seed)?.cages, third.cages)
        XCTAssertEqual(memo.lookup(kind: .sumCages, band: .beginner, seed: first.seed)?.givens, first.givens)
    }

    func testConcurrentAccessPreservesAcceptedBoard() throws {
        let memo = AcceptedNumericPuzzleMemo(capacity: 2)
        let puzzle = try XCTUnwrap(CalibratedPuzzleGenerator.generate(kind: .sumCages, difficulty: .easy, seed: 25))
        DispatchQueue.concurrentPerform(iterations: 64) { _ in
            memo.remember(puzzle)
            XCTAssertEqual(memo.lookup(kind: puzzle.kind, band: puzzle.difficulty, seed: puzzle.seed)?.cages,puzzle.cages)
        }
        XCTAssertEqual(memo.lookup(kind: puzzle.kind, band: puzzle.difficulty, seed: puzzle.seed)?.givens,puzzle.givens)
    }
}

#endif
