@testable import PuzzleMechanics
import Foundation
import XCTest
@testable import PuzzleCore

/// These source preferences are experimental and derived from the independent
/// 1,200-board sample of d624b352 (not a published difficulty capability table).
/// Every accepted candidate must pass the exact proof and independent rules.
final class CalibrationRecipeTrialsTests: XCTestCase {
    private enum Source {
        case legacy(Difficulty), variant
    }
    private struct Trial {
        let kind: PuzzleKind
        let tier: Difficulty
        let sources: [Source]
    }
    private let trials: [Trial] = [
        Trial(kind: .sudoku, tier: .beginner, sources: [.legacy(.beginner), .legacy(.easy), .legacy(.medium)]), // strongest observed source: 10/10
        Trial(kind: .sudoku, tier: .easy, sources: [.legacy(.medium), .legacy(.hard), .legacy(.expert)]), // strongest observed source: 9/10
        Trial(kind: .sudoku, tier: .medium, sources: [.legacy(.expert), .legacy(.hard)]), // strongest observed source: 7/10
        Trial(kind: .latinSquare, tier: .beginner, sources: [.legacy(.beginner), .legacy(.easy), .legacy(.medium), .legacy(.hard)]), // strongest observed source: 10/10
        Trial(kind: .latinSquare, tier: .easy, sources: [.legacy(.expert), .legacy(.hard), .legacy(.medium)]), // strongest observed source: 10/10
        Trial(kind: .shapeFit, tier: .easy, sources: [.legacy(.easy)]), // strongest observed source: 3/10
        Trial(kind: .shapeFit, tier: .medium, sources: [.legacy(.easy), .legacy(.beginner), .legacy(.medium)]), // strongest observed source: 6/10
        Trial(kind: .shapeFit, tier: .hard, sources: [.legacy(.beginner), .legacy(.easy)]), // strongest observed source: 1/10
        Trial(kind: .knightsTour, tier: .beginner, sources: [.legacy(.beginner)]), // strongest observed source: 8/10
        Trial(kind: .knightsTour, tier: .easy, sources: [.legacy(.easy), .legacy(.medium), .legacy(.beginner)]), // strongest observed source: 10/10
        Trial(kind: .knightsTour, tier: .medium, sources: [.legacy(.hard), .legacy(.expert)]), // strongest observed source: 4/10
        Trial(kind: .knightsTour, tier: .hard, sources: [.legacy(.expert), .legacy(.hard)]), // strongest observed source: 7/10
        Trial(kind: .knightsTour, tier: .expert, sources: [.legacy(.hard)]), // strongest observed source: 1/10
        Trial(kind: .skyscrapers, tier: .beginner, sources: [.legacy(.beginner), .legacy(.easy), .legacy(.hard), .legacy(.expert)]), // strongest observed source: 9/10
        Trial(kind: .skyscrapers, tier: .easy, sources: [.legacy(.easy), .legacy(.expert), .legacy(.hard), .legacy(.beginner)]), // strongest observed source: 5/10
        Trial(kind: .skyscrapers, tier: .medium, sources: [.legacy(.medium), .legacy(.easy), .legacy(.expert)]), // strongest observed source: 4/10
        Trial(kind: .skyscrapers, tier: .hard, sources: [.legacy(.hard), .legacy(.medium), .legacy(.expert)]), // strongest observed source: 7/10
        Trial(kind: .skyscrapers, tier: .expert, sources: [.legacy(.expert)]), // strongest observed source: 1/10
        Trial(kind: .cageMath, tier: .beginner, sources: [.legacy(.beginner)]), // strongest observed source: 9/10
        Trial(kind: .cageMath, tier: .easy, sources: [.legacy(.easy), .legacy(.medium), .legacy(.hard), .legacy(.expert), .legacy(.beginner)]), // strongest observed source: 10/10
        Trial(kind: .cageMath, tier: .medium, sources: [.legacy(.medium), .legacy(.expert), .legacy(.hard)]), // strongest observed source: 3/10
        Trial(kind: .cageMath, tier: .hard, sources: [.legacy(.hard), .legacy(.expert), .legacy(.medium)]), // strongest observed source: 4/10
        Trial(kind: .futoshiki, tier: .beginner, sources: [.legacy(.beginner), .legacy(.easy), .legacy(.medium)]), // strongest observed source: 10/10
        Trial(kind: .futoshiki, tier: .easy, sources: [.legacy(.medium), .legacy(.hard), .legacy(.expert)]), // strongest observed source: 5/10
        Trial(kind: .futoshiki, tier: .medium, sources: [.legacy(.expert), .legacy(.hard)]), // strongest observed source: 8/10
        Trial(kind: .futoshiki, tier: .hard, sources: [.legacy(.hard), .legacy(.expert)]), // strongest observed source: 1/10
        Trial(kind: .magicSquare, tier: .beginner, sources: [.legacy(.beginner), .legacy(.easy)]), // strongest observed source: 10/10
        Trial(kind: .magicSquare, tier: .easy, sources: [.legacy(.medium), .legacy(.expert), .legacy(.easy)]), // strongest observed source: 10/10
        Trial(kind: .magicSquare, tier: .medium, sources: [.legacy(.hard)]), // strongest observed source: 1/10
        Trial(kind: .magicSquare, tier: .hard, sources: [.legacy(.hard)]), // strongest observed source: 7/10
        Trial(kind: .magicSquare, tier: .expert, sources: [.legacy(.hard)]), // strongest observed source: 2/10
        Trial(kind: .sowing, tier: .beginner, sources: [.legacy(.easy), .variant, .legacy(.beginner)]), // strongest observed source: 3/10
        Trial(kind: .sowing, tier: .easy, sources: [.variant, .legacy(.beginner), .legacy(.easy), .legacy(.medium), .legacy(.hard)]), // strongest observed source: 8/16
        Trial(kind: .storehouseSowing, tier: .beginner, sources: [.variant, .legacy(.beginner), .legacy(.easy), .legacy(.medium), .legacy(.hard)]), // strongest observed source: 3/6
        Trial(kind: .storehouseSowing, tier: .easy, sources: [.variant, .legacy(.beginner), .legacy(.medium), .legacy(.easy), .legacy(.hard), .legacy(.expert)]), // strongest observed source: 2/6
        Trial(kind: .kropki, tier: .beginner, sources: [.legacy(.beginner), .legacy(.easy), .legacy(.medium)]), // strongest observed source: 10/10
        Trial(kind: .kropki, tier: .easy, sources: [.legacy(.hard), .legacy(.expert), .legacy(.medium), .legacy(.easy)]), // strongest observed source: 9/10
        Trial(kind: .kropki, tier: .medium, sources: [.legacy(.expert), .legacy(.hard)]), // strongest observed source: 3/10
        Trial(kind: .lightUp, tier: .beginner, sources: [.legacy(.beginner)]), // strongest observed source: 1/10
        Trial(kind: .lightUp, tier: .easy, sources: [.legacy(.easy), .legacy(.medium), .legacy(.beginner), .legacy(.expert)]), // strongest observed source: 10/10
        Trial(kind: .lightUp, tier: .medium, sources: [.legacy(.hard), .legacy(.expert)]), // strongest observed source: 10/10
        Trial(kind: .takuzu, tier: .beginner, sources: [.legacy(.beginner), .legacy(.easy), .legacy(.medium)]), // strongest observed source: 10/10
        Trial(kind: .takuzu, tier: .medium, sources: [.legacy(.hard), .legacy(.expert)]), // strongest observed source: 6/10
        Trial(kind: .takuzu, tier: .hard, sources: [.legacy(.hard), .legacy(.expert)]), // strongest observed source: 4/10
        Trial(kind: .takuzu, tier: .expert, sources: [.legacy(.expert)]), // strongest observed source: 5/10
        Trial(kind: .maze, tier: .beginner, sources: [.legacy(.beginner), .legacy(.easy)]), // strongest observed source: 6/10
        Trial(kind: .maze, tier: .easy, sources: [.legacy(.medium), .legacy(.hard), .legacy(.expert), .legacy(.easy), .legacy(.beginner)]), // strongest observed source: 10/10
        Trial(kind: .queens, tier: .beginner, sources: [.legacy(.beginner), .legacy(.easy), .legacy(.hard)]), // strongest observed source: 10/10
        Trial(kind: .queens, tier: .easy, sources: [.legacy(.medium), .legacy(.hard), .legacy(.expert)]), // strongest observed source: 5/10
        Trial(kind: .queens, tier: .medium, sources: [.legacy(.medium), .legacy(.hard), .legacy(.expert)]), // strongest observed source: 5/10
        Trial(kind: .queens, tier: .hard, sources: [.legacy(.expert), .legacy(.hard)]), // strongest observed source: 4/10
        Trial(kind: .towerOfHanoi, tier: .easy, sources: [.legacy(.beginner), .legacy(.easy), .legacy(.medium), .legacy(.hard), .legacy(.expert)]), // strongest observed source: 10/10
        Trial(kind: .towerOfHanoi, tier: .beginner, sources: [.variant]), // strongest observed source: 3/3
        Trial(kind: .jigsawSudoku, tier: .beginner, sources: [.legacy(.beginner)]), // strongest observed source: 10/10
        Trial(kind: .jigsawSudoku, tier: .easy, sources: [.legacy(.easy), .legacy(.medium), .legacy(.hard)]), // strongest observed source: 10/10
        Trial(kind: .jigsawSudoku, tier: .medium, sources: [.legacy(.hard)]), // strongest observed source: 2/10
        Trial(kind: .jigsawSudoku, tier: .hard, sources: [.legacy(.expert), .legacy(.hard)]), // strongest observed source: 10/10
        Trial(kind: .loneNumbers, tier: .easy, sources: [.legacy(.beginner), .legacy(.hard), .legacy(.expert), .legacy(.easy), .legacy(.medium)]), // strongest observed source: 10/10
        Trial(kind: .loneNumbers, tier: .medium, sources: [.legacy(.medium), .legacy(.easy)]), // strongest observed source: 3/10
        Trial(kind: .nonogram, tier: .beginner, sources: [.legacy(.easy), .legacy(.beginner), .legacy(.medium)]), // strongest observed source: 4/10
        Trial(kind: .nonogram, tier: .easy, sources: [.legacy(.medium), .legacy(.beginner), .legacy(.hard), .legacy(.easy), .legacy(.expert)]), // strongest observed source: 8/10
        Trial(kind: .nonogram, tier: .medium, sources: [.legacy(.hard), .legacy(.expert)]), // strongest observed source: 1/10
        Trial(kind: .nonogram, tier: .hard, sources: [.legacy(.hard), .legacy(.expert)]), // strongest observed source: 1/10
        Trial(kind: .nonogram, tier: .expert, sources: [.legacy(.expert)]), // strongest observed source: 1/10
        Trial(kind: .pegSolitaire, tier: .beginner, sources: [.variant]), // strongest observed source: 3/16
        Trial(kind: .pegSolitaire, tier: .easy, sources: [.variant, .legacy(.beginner)]), // strongest observed source: 6/16
        Trial(kind: .pegSolitaire, tier: .medium, sources: [.variant, .legacy(.beginner)]), // strongest observed source: 2/16
        Trial(kind: .pegSolitaire, tier: .hard, sources: [.legacy(.beginner)]), // strongest observed source: 1/10
        Trial(kind: .mapColouring, tier: .beginner, sources: [.legacy(.beginner), .legacy(.easy), .legacy(.medium), .legacy(.hard), .legacy(.expert)]), // strongest observed source: 10/10
        Trial(kind: .mapColouring, tier: .easy, sources: [.legacy(.expert), .legacy(.hard)]), // strongest observed source: 2/10
        Trial(kind: .waterJugs, tier: .beginner, sources: [.variant]), // strongest observed source: 8/16
        Trial(kind: .waterJugs, tier: .easy, sources: [.variant, .legacy(.easy), .legacy(.medium), .legacy(.beginner), .legacy(.hard)]), // strongest observed source: 8/16
        Trial(kind: .sumCages, tier: .beginner, sources: [.legacy(.beginner)]), // strongest observed source: 10/10
        Trial(kind: .sumCages, tier: .easy, sources: [.legacy(.easy), .legacy(.medium), .legacy(.expert), .legacy(.hard)]), // strongest observed source: 10/10
        Trial(kind: .sumCages, tier: .medium, sources: [.legacy(.hard), .legacy(.medium), .legacy(.expert)]), // strongest observed source: 6/10
        Trial(kind: .sumCages, tier: .hard, sources: [.legacy(.expert), .legacy(.hard)]), // strongest observed source: 2/10
        Trial(kind: .slidingTiles, tier: .beginner, sources: [.legacy(.beginner), .legacy(.easy)]), // strongest observed source: 8/10
        Trial(kind: .slidingTiles, tier: .easy, sources: [.legacy(.easy), .legacy(.beginner)]), // strongest observed source: 4/10
    ]

    func testRecipeTrialsIfRequested() throws {
        let env = ProcessInfo.processInfo.environment
        guard env["LOGICAL_CALIBRATION_RECIPES"] == "1" else { throw XCTSkip("Recipe qualification is opt-in") }
        let shard = Int(env["LOGICAL_CALIBRATION_SHARD"] ?? "0") ?? 0
        let shards = Int(env["LOGICAL_CALIBRATION_SHARDS"] ?? "1") ?? 1
        for (i, trial) in trials.enumerated() where i % shards == shard {
            for sample in 0..<2 {
                let seed = Seeds.combine(0x5245434950455452, Seeds.code(for: trial.kind), Seeds.code(for: trial.tier), UInt64(sample))
                var attempts = 0
                func provide(_ candidateSeed: UInt64) -> Puzzle? {
                    attempts += 1
                    var rng = SeededRandom(seed: Seeds.combine(candidateSeed, 0x535243))
                    // Prefer the strongest measured source but preserve
                    // alternate procedural approaches and exact seed replay.
                    let choice = trial.sources.count == 1 || rng.int(below: 4) != 0
                        ? trial.sources[0] : trial.sources[1+rng.int(below: trial.sources.count-1)]
                    switch choice {
                    case .legacy(let level):
                        return PuzzleGenerator.generate(kind: trial.kind, difficulty: level, seed: candidateSeed)
                    case .variant:
                        return CalibrationMoveCandidates.candidate(kind: trial.kind, seed: candidateSeed)
                    }
                }
                let found = CertifiedCandidateSearch.search(kind: trial.kind, requested: trial.tier, seed: seed, candidate: provide)
                let attemptsUsed = attempts
                XCTAssertLessThanOrEqual(attemptsUsed, 32)
                if let found {
                    XCTAssertEqual(found.evidence.provisionalBand, trial.tier)
                    XCTAssertEqual(Optional(found.board), provide(found.reproductionSeed))
                }
                print("CALIBRATION_RECIPE \(trial.kind.rawValue) \(trial.tier.rawValue) \(seed) \(found == nil ? "unavailable" : "certified") attempts=\(attemptsUsed) accepted=\(found.map { String($0.reproductionSeed) } ?? "none")")
            }
        }
    }
}
