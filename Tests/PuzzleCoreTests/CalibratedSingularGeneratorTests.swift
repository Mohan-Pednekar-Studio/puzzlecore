@testable import PuzzleMechanics
import Foundation
import XCTest
@testable import PuzzleCore

final class CalibratedSingularGeneratorTests: XCTestCase {
    func testExclusivePreparationIsSeparateFromOrdinaryAndFailsClosed() {
        XCTAssertEqual(Difficulty.allCases.count,5)
        XCTAssertNil(CalibratedSingularGenerator.replay(kind:.towerOfHanoi,seed:1))
        XCTAssertNil(CalibratedSingularGenerator.prepare(seed:1,maximumRoots:0))
        XCTAssertEqual(PuzzleGenerator.currentVersion,1)
    }

    func testExclusivePreparationIfRequested() throws {
        let env = ProcessInfo.processInfo.environment
        guard env["LOGICAL_CALIBRATION_SINGULAR_PREPARE"] == "1" else { throw XCTSkip("Exclusive prewarming is opt-in") }
        let shard = Int(env["LOGICAL_CALIBRATION_SHARD"] ?? "0") ?? 0
        let shards = Int(env["LOGICAL_CALIBRATION_SHARDS"] ?? "1") ?? 1
        if shard == 0 {
            // Exact procedural regression from the earlier independent guided
            // experiment. This seed is never used by a player-facing recipe.
            let anchor = try XCTUnwrap(CalibratedSingularGenerator.replay(kind:.nonogram,seed:6912753994810588361))
            let proof = LogicalDifficultyCalibration.assessSingular(anchor)
            XCTAssertEqual(proof.status,.certified)
            XCTAssertTrue(PuzzleValidator.validate(anchor).isValid)
            print("CALIBRATION_SINGULAR_ANCHOR depth=\(proof.depth ?? -1) decisive=\(proof.decisiveCells) effort=\(proof.emptyCells) operations=\(proof.operations)")
        }
        for i in 0..<4 where i % shards == shard {
            // Independent fresh roots, never the observed example used as a
            // fixed gameplay seed.
            let seed = Seeds.combine(0x53494E4750524556,UInt64(i))
            let p = CalibratedSingularGenerator.prepare(seed:seed,maximumRoots:32)
            if let p {
                XCTAssertEqual(p.calibratedRecipe?.source,.singularGuided)
                XCTAssertTrue(p.id.hasPrefix("singular-v2-"))
                XCTAssertTrue(PuzzleValidator.validate(p).isValid)
                XCTAssertNil(SharedPuzzle(sharing:p))
                XCTAssertEqual(Optional(p),CalibratedSingularGenerator.replay(kind:p.kind,seed:p.seed))
                let proof = LogicalDifficultyCalibration.assessSingular(p)
                XCTAssertEqual(proof.status,.certified)
                print("CALIBRATION_SINGULAR_PREPARE \(seed) certified accepted=\(p.seed) family=\(p.kind.rawValue) depth=\(proof.depth ?? -1) decisive=\(proof.decisiveCells) effort=\(proof.emptyCells)")
            } else {
                print("CALIBRATION_SINGULAR_PREPARE \(seed) unavailable accepted=none")
            }
        }
    }
}
