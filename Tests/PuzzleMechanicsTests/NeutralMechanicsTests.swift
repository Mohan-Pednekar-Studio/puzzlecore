import XCTest
import Foundation
import PuzzleMechanics

/// Deliberately imports no product wrapper, packages or entitlement catalog.
final class NeutralMechanicsTests: XCTestCase {
    func testGenerationAndRoundtripKeepStableRawIdentityWithoutProductPolicy() throws {
        for (kind, difficulty) in [(PuzzleKind.sudoku, Difficulty.beginner), (.maze, .easy), (.takuzu, .easy)] {
            let a = PuzzleGenerator.generate(kind: kind, difficulty: difficulty, seed: 42)
            let b = PuzzleGenerator.generate(kind: kind, difficulty: difficulty, seed: 42)
            XCTAssertEqual(a, b)
            XCTAssertEqual(a.id, "\(kind.rawValue)-\(difficulty.rawValue)-42")
            XCTAssertTrue(PuzzleValidator.validate(a).isValid)
            XCTAssertEqual(try JSONDecoder().decode(Puzzle.self, from: JSONEncoder().encode(a)), a)
        }
        XCTAssertEqual(Difficulty.allCases.map(\.rawValue), ["beginner", "easy", "medium", "hard", "expert"])
    }
}
