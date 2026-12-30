import XCTest
@testable import PuzzleMechanics

final class PandiagonalSquareTests: XCTestCase {
    func testCompleteUniqueUniverseAndWrappedRules() {
        let all = PandiagonalSquare.solutions
        XCTAssertEqual(all.count, 384)
        XCTAssertEqual(Set(all).count, 384)
        XCTAssertTrue(all.allSatisfy(PandiagonalSquare.valid))
        XCTAssertEqual(PandiagonalSquare.lines.count, 16)
        XCTAssertEqual(Set(PandiagonalSquare.lines).count, 16)
        let ordinary = [16,3,2,13,5,10,11,8,9,6,7,12,4,15,14,1]
        XCTAssertFalse(PandiagonalSquare.valid(ordinary))
        XCTAssertFalse(PandiagonalSquare.valid(Array(repeating: 0, count: 16)))
    }

    func testGeneratedUniqueReplayAndDistinctDeductionClasses() throws {
        for kind in [PandiagonalSquare.DeductionClass.direct, .lineCandidates] {
            var seen = Set<[Int]>()
            for seed in UInt64(1)...64 {
                let puzzle = try XCTUnwrap(PandiagonalSquare.generate(seed: seed, deduction: kind))
                XCTAssertEqual(puzzle, PandiagonalSquare.generate(seed: seed, deduction: kind))
                XCTAssertTrue(PandiagonalSquare.valid(puzzle.solution))
                XCTAssertEqual(PandiagonalSquare.compatible(puzzle.clues), [puzzle.solution])
                XCTAssertEqual(PandiagonalSquare.classify(puzzle.clues), kind)
                XCTAssertEqual(PandiagonalSquare.solve(puzzle.clues, advanced: true), puzzle.solution)
                if kind == .lineCandidates {
                    XCTAssertNotEqual(PandiagonalSquare.solve(puzzle.clues, advanced: false), puzzle.solution)
                } else {
                    XCTAssertEqual(PandiagonalSquare.solve(puzzle.clues, advanced: false), puzzle.solution)
                }
                seen.insert(puzzle.clues)
            }
            XCTAssertGreaterThan(seen.count, 50)
        }
    }

    func testAmbiguousAndMalformedAreNotAccepted() {
        XCTAssertNil(PandiagonalSquare.classify(Array(repeating: 0, count: 16)))
        XCTAssertNil(PandiagonalSquare.classify(Array(repeating: 1, count: 16)))
        XCTAssertNil(PandiagonalSquare.classify([1]))
        XCTAssertTrue(PandiagonalSquare.compatible(Array(repeating: 17, count: 16)).isEmpty)
        XCTAssertNil(PandiagonalSquare.generate(seed: 1, deduction: .direct, attemptLimit: 0))
        XCTAssertNil(PandiagonalSquare.generate(seed: 1, deduction: .direct, attemptLimit: 4097))
    }
}
