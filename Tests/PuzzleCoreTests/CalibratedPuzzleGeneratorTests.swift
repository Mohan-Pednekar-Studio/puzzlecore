@testable import PuzzleMechanics
import Foundation
import XCTest
@testable import PuzzleCore

final class CalibratedPuzzleGeneratorTests: XCTestCase {
    func testProfileHasAtLeastTwoActualBandsForEveryFamilyWithoutActivatingV2() {
        XCTAssertEqual(PuzzleGenerator.currentVersion, 1)
        for family in PuzzleKind.allCases {
            let supported = CalibratedPuzzleGenerator.availableDifficulties(for: family)
            XCTAssertGreaterThanOrEqual(supported.count, 2, "\(family)")
            XCTAssertEqual(supported, supported.sorted())
        }
        XCTAssertEqual(CalibratedPuzzleGenerator.availableDifficulties(for: .towerOfHanoi), [.beginner,.easy])
        XCTAssertFalse(CalibratedPuzzleGenerator.supports(.expert, for: .maze))
        XCTAssertNil(CalibratedPuzzleGenerator.generate(kind: .maze, difficulty: .expert, seed: 809))
    }

    func testVersionedSeedAlwaysReplaysAcceptedBoardAndPreservesActualBand() throws {
        for tier in [Difficulty.beginner,.easy] {
            let made = try XCTUnwrap(CalibratedPuzzleGenerator.generate(kind: .towerOfHanoi, difficulty: tier, seed: 314))
            XCTAssertEqual(made.difficulty,tier)
            XCTAssertEqual(made.calibratedRecipe?.version,2)
            XCTAssertTrue(PuzzleValidator.validate(made).isValid)
            XCTAssertEqual(Optional(made),CalibratedPuzzleGenerator.replay(kind: made.kind, difficulty: made.difficulty, seed: made.seed))
        }
    }
    func testProfileQualificationIfRequested() throws {
        let env = ProcessInfo.processInfo.environment
        guard env["LOGICAL_CALIBRATION_PROFILE"] == "1" else { throw XCTSkip("Versioned profile trial is opt-in") }
        let shard = Int(env["LOGICAL_CALIBRATION_SHARD"] ?? "0") ?? 0
        let shards = Int(env["LOGICAL_CALIBRATION_SHARDS"] ?? "1") ?? 1
        for (i, kind) in PuzzleKind.allCases.enumerated() where i % shards == shard {
            for tier in CalibratedPuzzleGenerator.availableDifficulties(for: kind) {
                for sample in 0..<3 {
                    let seed = Seeds.combine(0x50524F46494C4554, Seeds.code(for: kind), Seeds.code(for: tier), UInt64(sample))
                    let p = CalibratedPuzzleGenerator.generate(kind: kind, difficulty: tier, seed: seed)
                    if let p {
                        XCTAssertEqual(p.difficulty,tier)
                        XCTAssertTrue(PuzzleValidator.validate(p).isValid)
                        XCTAssertEqual(Optional(p), CalibratedPuzzleGenerator.replay(kind: kind, difficulty: tier, seed: p.seed))
                    }
                    print("CALIBRATION_PROFILE \(kind.rawValue) \(tier.rawValue) \(seed) \(p == nil ? "unavailable" : "certified") accepted=\(p.map { String($0.seed) } ?? "none")")
                }
            }
        }
    }
}
