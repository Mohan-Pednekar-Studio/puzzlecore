@testable import PuzzleMechanics
import XCTest
@testable import PuzzleCore

final class CalibrationMoveCandidatesTests: XCTestCase {
    func testProceduralCandidatesAreValidAndRatedIndependentlyOfLegacyParameterLabels() {
        // No fixed player boards: each candidate derives from a seeded legal
        // reverse construction or randomized starting-state parameter recipe.
        for kind in [PuzzleKind.pegSolitaire, .sowing, .storehouseSowing, .waterJugs, .towerOfHanoi] {
            var valid = 0
            var bands = Set<Difficulty>()
            for index in 0..<16 {
                let seed = Seeds.combine(0x4D4F5645414E4348, Seeds.code(for: kind), UInt64(index))
                guard let p = CalibrationMoveCandidates.candidate(kind: kind, seed: seed) else { continue }
                XCTAssertTrue(PuzzleValidator.validate(p).isValid, "\(kind) \(seed)")
                XCTAssertEqual(Optional(p), CalibrationMoveCandidates.candidate(kind: kind, seed: seed))
                let evidence = LogicalDifficultyCalibration.assess(p)
                XCTAssertNotEqual(evidence.status, .invalidBoard, "\(kind) \(seed)")
                if let band = evidence.provisionalBand { bands.insert(band) }
                valid += 1
                print("CALIBRATION_VARIANT \(kind.rawValue) \(seed) \(evidence.status.rawValue) \(evidence.provisionalBand?.rawValue ?? "none")")
            }
            XCTAssertGreaterThan(valid, 0, "\(kind)")
            print("CALIBRATION_VARIANT_BANDS \(kind.rawValue) \(bands.sorted().map(\.rawValue).joined(separator: ","))")
        }
    }
}
