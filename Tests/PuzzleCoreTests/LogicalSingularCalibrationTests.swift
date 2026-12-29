@testable import PuzzleMechanics
import Foundation
import XCTest
@testable import PuzzleCore

final class LogicalSingularCalibrationTests: XCTestCase {
    func testOrdinaryCosmicAndLongMechanicalMovesCannotQualifyAsSingular() {
        // Actual nested-Cosmic anchor from the independently seeded corpus.
        let p = PuzzleGenerator.generate(kind: .takuzu, difficulty: .expert, seed: 8089898887916299419)
        let evidence = LogicalDifficultyCalibration.assessSingular(p)
        XCTAssertEqual(evidence.status, .ordinaryAdequate)
        XCTAssertEqual(evidence.ordinaryBand, .expert)
        let hanoi = PuzzleGenerator.generate(kind: .towerOfHanoi, difficulty: .expert, seed: 629)
        XCTAssertEqual(LogicalDifficultyCalibration.assessSingular(hanoi).status, .unsupportedFamily)
        XCTAssertEqual(LogicalDifficultyCalibration.assessSingular(p, operationLimit: 0).status, .outsideProofBudget)
    }

    func testExtendedSingularProbeIfRequested() throws {
        let env = ProcessInfo.processInfo.environment
        guard env["LOGICAL_CALIBRATION_SINGULAR"] == "1" else { throw XCTSkip("Exclusive proof probe is opt-in") }
        let shard = Int(env["LOGICAL_CALIBRATION_SHARD"] ?? "0") ?? 0
        let shards = Int(env["LOGICAL_CALIBRATION_SHARDS"] ?? "1") ?? 1
        let families: [(PuzzleKind,Difficulty)] = [
            (.knightsTour,.hard), (.skyscrapers,.expert), (.magicSquare,.hard),
            (.takuzu,.expert), (.nonogram,.expert)
        ]
        for (i, pair) in families.enumerated() where i % shards == shard {
            for sample in 0..<8 {
                let seed = Seeds.combine(0x53494E47554C4152, Seeds.code(for: pair.0), UInt64(sample))
                let p = PuzzleGenerator.generate(kind: pair.0, difficulty: pair.1, seed: seed)
                let proof = LogicalDifficultyCalibration.assessSingular(p)
                XCTAssertNotEqual(proof.status, .invalidBoard)
                if proof.status == .certified {
                    XCTAssertTrue(PuzzleValidator.validate(p).isValid)
                    XCTAssertEqual(proof.depth, 3)
                    XCTAssertGreaterThanOrEqual(proof.emptyCells, 20)
                    XCTAssertGreaterThanOrEqual(proof.decisiveCells, 3)
                }
                print("CALIBRATION_SINGULAR \(pair.0.rawValue) \(pair.1.rawValue) \(seed) \(proof.status.rawValue) \(proof.ordinaryBand?.rawValue ?? "none") depth=\(proof.depth ?? -1) decisive=\(proof.decisiveCells) effort=\(proof.emptyCells) operations=\(proof.operations)")
            }
        }
    }
}
