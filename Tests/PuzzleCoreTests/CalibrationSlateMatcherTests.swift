@testable import PuzzleMechanics
import XCTest
@testable import PuzzleCore

final class CalibrationSlateMatcherTests: XCTestCase {
    func testExactMatchingAvoidsGreedyFamilyCollisionAndPreservesSlotOrder() {
        // Synthetic capability fixtures only; these are not actual family
        // ratings or a released support matrix.
        let support: [PuzzleKind: Set<Difficulty>] = [
            .maze: [.beginner, .easy], .queens: [.beginner, .medium],
            .sudoku: [.easy, .medium], .latinSquare: [.beginner, .easy]
        ]
        let pool = [PuzzleKind.maze, .queens, .sudoku, .latinSquare]
        let tiers = [Difficulty.beginner, .easy, .medium, .beginner]
        for seed in 0..<40 {
            let selected = CalibrationSlateMatcher.distinctFamilies(for: tiers, in: pool, supported: support, seed: UInt64(seed))
            XCTAssertNotNil(selected)
            guard let selected else { continue }
            XCTAssertEqual(Set(selected).count, tiers.count)
            for (family, tier) in zip(selected, tiers) { XCTAssertTrue(support[family]!.contains(tier)) }
            XCTAssertEqual(selected, CalibrationSlateMatcher.distinctFamilies(for: tiers, in: pool, supported: support, seed: UInt64(seed)))
        }
    }

    func testInsufficientHighTierFamiliesFailsClosedRatherThanSubstituting() {
        let support: [PuzzleKind: Set<Difficulty>] = [
            .maze: [.beginner, .easy], .queens: [.medium, .expert], .sudoku: [.hard, .expert]
        ]
        let pool = [PuzzleKind.maze, .queens, .sudoku]
        XCTAssertNil(CalibrationSlateMatcher.distinctFamilies(for: [.expert, .expert, .expert], in: pool, supported: support, seed: 1))
        XCTAssertNil(CalibrationSlateMatcher.distinctFamilies(for: [.hard], in: [.maze], supported: support, seed: 1))
        XCTAssertNil(CalibrationSlateMatcher.distinctFamilies(for: [.beginner, .easy], in: [.maze, .maze], supported: support, seed: 1))
    }
}
