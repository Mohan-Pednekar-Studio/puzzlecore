@testable import PuzzleMechanics
import XCTest
@testable import PuzzleCore

final class CertifiedCandidateSearchTests: XCTestCase {
    func testAProcedurallyGeneratedBoardCannotBeRelabelledIntoAHigherBand() {
        var calls = 0
        let rejected = CertifiedCandidateSearch.search(kind: .towerOfHanoi, requested: .expert, seed: 93, maximumCandidates: 3) { seed in
            calls += 1
            return PuzzleGenerator.generate(kind: .towerOfHanoi, difficulty: .expert, seed: seed)
        }
        XCTAssertNil(rejected)
        XCTAssertEqual(calls, 3)
    }

    func testAcceptedSeedReplaysIdenticallyEvenAfterARejectedCandidate() {
        // Candidate seed 93 is deliberately unavailable in this test
        // provider; the retry is a real, independently generated puzzle.
        let provider: (UInt64) -> Puzzle? = {
            if $0 == 93 { return nil }
            return PuzzleGenerator.generate(kind: .towerOfHanoi, difficulty: .easy, seed: $0)
        }
        let result = CertifiedCandidateSearch.search(kind: .towerOfHanoi, requested: .easy, seed: 93, maximumCandidates: 3, candidate: provider)
        XCTAssertNotNil(result)
        guard let result else { return }
        XCTAssertNotEqual(result.reproductionSeed, 93)
        XCTAssertEqual(result.evidence.provisionalBand, .easy)
        XCTAssertEqual(Optional(result.board), provider(result.reproductionSeed))
        XCTAssertEqual(result, CertifiedCandidateSearch.search(kind: .towerOfHanoi, requested: .easy, seed: result.reproductionSeed, candidate: provider))
    }
}
