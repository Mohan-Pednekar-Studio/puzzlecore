@testable import PuzzleMechanics
import Foundation
import XCTest
@testable import PuzzleCore

/// Offline prewarm-only qualification for the two families with real Cosmic
/// proof anchors but one miss under the ordinary 32-candidate admission
/// budget. This does not extend the interactive attempt limit or spend an
/// attempt. Fresh deterministic seeds are prepared before publication.
final class CalibrationRareCosmicTrialsTests: XCTestCase {
    func testRareCosmicQualificationIfRequested() throws {
        let env = ProcessInfo.processInfo.environment
        guard env["LOGICAL_CALIBRATION_RARE"] == "1" else { throw XCTSkip("Rare-tier prewarm trial is opt-in") }
        let shard = Int(env["LOGICAL_CALIBRATION_SHARD"] ?? "0") ?? 0
        let shards = Int(env["LOGICAL_CALIBRATION_SHARDS"] ?? "1") ?? 1
        let families: [(PuzzleKind,Difficulty)] = [(.knightsTour,.hard),(.nonogram,.expert)]
        for (i,trial) in families.enumerated() where i % shards == shard {
            for sample in 0..<6 {
                let seed = Seeds.combine(0x52415245434F534D,Seeds.code(for:trial.0),UInt64(sample))
                var attempts = 0
                func provider(_ seed: UInt64) -> Puzzle? {
                    attempts += 1
                    return PuzzleGenerator.generate(kind:trial.0,difficulty:trial.1,seed:seed)
                }
                var found: CertifiedCandidateSearch.Candidate?
                for chunk in 0..<4 {
                    let chunkSeed = chunk == 0 ? seed : Seeds.combine(seed,UInt64(chunk))
                    if let result = CertifiedCandidateSearch.search(kind:trial.0,requested:.expert,seed:chunkSeed,candidate:provider) {
                        found = result; break
                    }
                }
                let used = attempts
                XCTAssertLessThanOrEqual(used,128)
                if let found {
                    let replay = CertifiedCandidateSearch.search(kind:trial.0,requested:.expert,seed:found.reproductionSeed,
                                                                 maximumCandidates:1,candidate:provider)
                    XCTAssertEqual(found,replay)
                    XCTAssertTrue(PuzzleValidator.validate(found.board).isValid)
                }
                print("CALIBRATION_RARE \(trial.0.rawValue) \(seed) \(found == nil ? "unavailable" : "certified") attempts=\(used) accepted=\(found.map {String($0.reproductionSeed)} ?? "none")")
            }
        }
    }
}
