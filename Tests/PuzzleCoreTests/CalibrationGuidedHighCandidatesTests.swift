@testable import PuzzleMechanics
import Foundation
import XCTest
@testable import PuzzleCore

final class CalibrationGuidedHighCandidatesTests: XCTestCase {
    func testGuidedQualificationIfRequested() throws {
        let env = ProcessInfo.processInfo.environment
        guard env["LOGICAL_CALIBRATION_GUIDED"] == "1" else { throw XCTSkip("Guided high-tier search is opt-in") }
        let shard = Int(env["LOGICAL_CALIBRATION_SHARD"] ?? "0") ?? 0
        let shards = Int(env["LOGICAL_CALIBRATION_SHARDS"] ?? "1") ?? 1
        let families: [PuzzleKind] = [.knightsTour, .skyscrapers, .magicSquare, .takuzu, .nonogram]
        for (i, kind) in families.enumerated() where i % shards == shard {
            for sample in 0..<4 {
                let seed = Seeds.combine(0x4755494445445452,Seeds.code(for: kind),UInt64(sample))
                for singular in [false,true] {
                    let result = CalibrationGuidedHighCandidates.search(kind: kind, seed: seed, singular: singular)
                    if let result {
                        XCTAssertTrue(PuzzleValidator.validate(result.puzzle).isValid)
                        if singular {
                            XCTAssertEqual(LogicalDifficultyCalibration.assessSingular(result.puzzle).status,.certified)
                        } else {
                            XCTAssertEqual(LogicalDifficultyCalibration.assess(result.puzzle).provisionalBand,.expert)
                        }
                    }
                    print("CALIBRATION_GUIDED \(kind.rawValue) \(singular ? "singular" : "cosmic") \(seed) \(result == nil ? "unavailable" : "certified") tested=\(result?.tested ?? 0) operations=\(result?.operations ?? 0)")
                }
            }
        }
    }
}
