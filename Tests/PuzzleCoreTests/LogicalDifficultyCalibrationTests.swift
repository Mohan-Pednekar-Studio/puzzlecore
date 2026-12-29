@testable import PuzzleMechanics
import Foundation
import XCTest
@testable import PuzzleCore

final class LogicalDifficultyCalibrationTests: XCTestCase {
    private func relabel(_ p: Puzzle, _ d: Difficulty, givens: [Int?]? = nil,
                         solution: [Int]? = nil) -> Puzzle {
        Puzzle(kind: p.kind, difficulty: d, seed: p.seed, size: p.size,
               givens: givens ?? p.givens, solution: solution ?? p.solution,
               inequalities: p.inequalities, rowClues: p.rowClues, columnClues: p.columnClues,
               layout: p.layout, cages: p.cages)
    }

    func testDirectOneCellProofIsLunarRegardlessOfLabelOrGridSize() {
        // Derive a one-cell educational test position from a generated board;
        // no player-facing fixed puzzle or solution is introduced.
        for kind in PuzzleKind.allCases where LogicalDifficultyCalibration.instrumentedFamilies.contains(kind) {
            if [.maze, .shapeFit].contains(kind) || kind.isMoveBased { continue }
            let board = PuzzleGenerator.generate(kind: kind, difficulty: .easy, seed: 1405)
            var givens = board.solution.map(Optional.some)
            // Queens and map boards have different variable granularity. Keep
            // legal givens (whole regions and queens only), not invisible marks.
            switch kind {
            case .queens:
                givens = board.solution.map { $0 == 1 ? 1 : nil }
                if let queen = board.solution.firstIndex(of: 1) { givens[queen] = nil }
            case .mapColouring:
                // Choose a region that was genuinely unknown in this unique
                // generated puzzle. A region originally supplied as a clue
                // need not be forced when removed from the full solution.
                let unknown = board.givens.firstIndex(where: { $0 == nil })!
                let region = board.layout![unknown]
                for i in board.givens.indices where board.layout![i] == region { givens[i] = nil }
            case .lightUp:
                let white = board.solution.indices.first { board.layout![$0] == LightUp.white && board.solution[$0] == 0 }!
                givens[white] = nil  // an existing bulb forces it to remain dark
            case .loneNumbers:
                let shaded = board.solution.firstIndex(of: 1)!
                let neighbor = MapColouring.neighbours(shaded, n: board.size).first!
                givens[neighbor] = nil  // adjacent to a known shaded square
            default: givens[0] = nil
            }
            let direct = relabel(board, .expert, givens: givens)
            let evidence = LogicalDifficultyCalibration.assess(direct)
            XCTAssertEqual(evidence.status, .measured, "\(kind)")
            XCTAssertEqual(evidence.provisionalBand, .beginner, "\(kind)")
            XCTAssertEqual(evidence.provedAlternatives, 0)
            XCTAssertEqual(evidence.emptyCells, givens.filter { $0 == nil }.count)
            XCTAssertEqual(evidence, LogicalDifficultyCalibration.assess(relabel(direct, .beginner)))
        }
    }

    func testRepeatingDirectDeductionsDoesNotRaiseReasoningBand() {
        let board = PuzzleGenerator.generate(kind: .latinSquare, difficulty: .hard, seed: 711)
        var small = board.solution.map(Optional.some); small[0] = nil
        var long = board.solution.map(Optional.some)
        for row in 0..<board.size { long[row * board.size + row] = nil }
        let a = LogicalDifficultyCalibration.assess(relabel(board, .beginner, givens: small))
        let b = LogicalDifficultyCalibration.assess(relabel(board, .expert, givens: long))
        XCTAssertEqual(a.provisionalBand, .beginner)
        XCTAssertEqual(b.provisionalBand, a.provisionalBand)
        XCTAssertGreaterThan(b.emptyCells, a.emptyCells)
    }

    func testNominalDifficultyCannotInfluenceProofAndBudgetFailsClosed() {
        let board = PuzzleGenerator.generate(kind: .sudoku, difficulty: .medium, seed: 613)
        let evidence = LogicalDifficultyCalibration.assess(board)
        XCTAssertEqual(evidence, LogicalDifficultyCalibration.assess(relabel(board, .beginner)))
        XCTAssertEqual(evidence, LogicalDifficultyCalibration.assess(relabel(board, .expert)))
        let exhausted = LogicalDifficultyCalibration.assess(board, operationLimit: 0)
        XCTAssertEqual(exhausted.status, .outsideProofBudget)
        XCTAssertNil(exhausted.provisionalBand)
        XCTAssertEqual(exhausted.proofOperations, 0)
    }

    func testCorruptedReferenceAndMultipleSolutionsNeverGetCertified() {
        let p = PuzzleGenerator.generate(kind: .latinSquare, difficulty: .easy, seed: 211)
        var invalid = p.solution; invalid[0] = 0
        XCTAssertEqual(LogicalDifficultyCalibration.assess(relabel(p, .expert, solution: invalid)).status, .invalidBoard)
        let empty = relabel(p, .expert, givens: Array(repeating: nil, count: p.cellCount))
        let result = LogicalDifficultyCalibration.assess(empty, operationLimit: 500)
        XCTAssertNil(result.provisionalBand)
        XCTAssertEqual(result.status, .outsideProofBudget)
    }

    func testSpatialLabelsAreNotEvidenceAndBudgetFailsClosed() {
        for kind in [PuzzleKind.maze, .shapeFit] {
            let board = PuzzleGenerator.generate(kind: kind, difficulty: .easy, seed: 640)
            let evidence = LogicalDifficultyCalibration.assess(board)
            XCTAssertEqual(evidence, LogicalDifficultyCalibration.assess(relabel(board, .expert)))
            XCTAssertEqual(evidence, LogicalDifficultyCalibration.assess(relabel(board, .beginner)))
            XCTAssertNotEqual(evidence.status, .invalidBoard)
            XCTAssertEqual(LogicalDifficultyCalibration.assess(board, operationLimit: 0).status, .outsideProofBudget)
            XCTAssertNil(LogicalDifficultyCalibration.assess(board, operationLimit: 0).provisionalBand)
        }
    }

    func testMoveProofsUseActualMovesAndDoNotUseNominalTier() {
        for kind in PuzzleKind.allCases where kind.isMoveBased {
            let puzzle = PuzzleGenerator.generate(kind: kind, difficulty: .easy, seed: 690)
            let evidence = LogicalDifficultyCalibration.assess(puzzle)
            XCTAssertEqual(evidence, LogicalDifficultyCalibration.assess(relabel(puzzle, .expert)), "\(kind)")
            XCTAssertEqual(evidence, LogicalDifficultyCalibration.assess(relabel(puzzle, .beginner)), "\(kind)")
            XCTAssertNotEqual(evidence.status, .invalidBoard, "\(kind)")
            XCTAssertNil(LogicalDifficultyCalibration.assess(puzzle, operationLimit: 0).provisionalBand)
        }
    }

    func testLongHanoiDoesNotRaiseTheRecursiveStrategyBand() {
        for tier in Difficulty.allCases {
            let puzzle = PuzzleGenerator.generate(kind: .towerOfHanoi, difficulty: tier, seed: 690)
            let evidence = LogicalDifficultyCalibration.assess(puzzle)
            XCTAssertEqual(evidence.status, .measured)
            XCTAssertEqual(evidence.provisionalBand, .easy)
        }
    }

    func testExtendedCorpusSixCellSumCageRemainsValid() {
        // Actual three reproducible seeds from the independent corpus; the
        // normal generator may attach a leftover cell to a five-cell cage.
        for seed in [UInt64(4727148502265978694), 5288538504394736510, 16978396564261097114] {
            let p = PuzzleGenerator.generate(kind: .sumCages, difficulty: .expert, seed: seed)
            XCTAssertTrue(PuzzleValidator.validate(p).isValid)
            XCTAssertTrue(p.cages!.contains { $0.cells.count > 5 })
            XCTAssertNotEqual(LogicalDifficultyCalibration.assess(p).status, .invalidBoard)
        }
    }

    func testPegResourceProofCannotRuleOutWinningGeneratedMoves() {
        for tier in [Difficulty.beginner, .medium, .expert] {
            let p = PuzzleGenerator.generate(kind: .pegSolitaire, difficulty: tier, seed: 6381)
            let weights = MoveDifficultyProof.pegPotentials(p)
            XCTAssertFalse(weights.isEmpty)
            let target = p.solution.firstIndex(of: 1)!
            var state = p.startEntries
            let plan = PegSolitaire.solve(p, entries: state)!
            for move in plan {
                let next = MoveRules.result(of: move, in: p, entries: state)!
                for weight in weights {
                    let before = state.indices.reduce(0) { $0 + (state[$1] == 1 ? weight[$1] : 0) }
                    let after = next.indices.reduce(0) { $0 + (next[$1] == 1 ? weight[$1] : 0) }
                    XCTAssertGreaterThanOrEqual(before, after)
                    XCTAssertGreaterThanOrEqual(after, weight[target])
                }
                state = next
            }
            XCTAssertEqual(state, p.solution.map(Optional.some))
        }
    }

    func testHanoiHasTwoPossibleRulePreservingReasoningBands() {
        // Procedural test-only starts from the target, with two exposed discs
        // on different pegs. This demonstrates a direct ordering strategy is
        // possible without changing rules (not a player-facing fixed puzzle).
        for seed in [UInt64(638), 719, 910] {
            let p = PuzzleGenerator.generate(kind: .towerOfHanoi, difficulty: .easy, seed: seed)
            let goal = TowerOfHanoi.target(p)
            let other = (0..<3).filter { $0 != goal }
            var rng = SeededRandom(seed: seed)
            let pegs = rng.shuffled(other)
            var layout = p.layout!
            for i in 0..<p.size { layout[i] = goal }
            layout[0] = pegs[0]; layout[1] = pegs[1]
            layout[p.size] = 2
            let candidate = Puzzle(kind: p.kind, difficulty: .beginner, seed: seed, size: p.size,
                                   givens: p.givens, solution: p.solution, layout: layout)
            XCTAssertTrue(TowerOfHanoi.isWellFormed(candidate))
            XCTAssertTrue(TowerOfHanoi.isSolvable(candidate))
            XCTAssertEqual(LogicalDifficultyCalibration.assess(candidate).provisionalBand, .beginner)
            XCTAssertEqual(LogicalDifficultyCalibration.assess(p).provisionalBand, .easy)
        }
    }

    func testStratifiedGeneratedShadowCorpus() {
        // The PR smoke corpus is reproducible and relatively small.
        printCorpus(repetitions: 1, shard: 0, shards: 1, operationLimit: 5_000, includeBase: true)
    }

    func testExtendedCorpusIfRequested() throws {
        // Dedicated Linux-only sample, not a gate on each ordinary PR.
        let env = ProcessInfo.processInfo.environment
        guard let count = Int(env["LOGICAL_CALIBRATION_SEEDS"] ?? ""), (2...20).contains(count) else {
            throw XCTSkip("Extended calibration corpus requires an explicit engineering sample")
        }
        let shard = Int(env["LOGICAL_CALIBRATION_SHARD"] ?? "0") ?? 0
        let shards = Int(env["LOGICAL_CALIBRATION_SHARDS"] ?? "1") ?? 1
        guard (1...24).contains(shards), (0..<shards).contains(shard) else {
            XCTFail("Invalid corpus shard"); return
        }
        printCorpus(repetitions: count, shard: shard, shards: shards,
                    operationLimit: LogicalDifficultyCalibration.maxOperations, includeBase: false)
    }

    private func printCorpus(repetitions: Int, shard: Int, shards: Int, operationLimit: Int, includeBase: Bool) {
        // These are engineering hypotheses, not a shipped support matrix or
        // human timing claim. Extended seeds don't overlap the smoke corpus.
        for (familyIndex, kind) in PuzzleKind.allCases.enumerated()
        where LogicalDifficultyCalibration.instrumentedFamilies.contains(kind) && familyIndex % shards == shard {
            for requested in Difficulty.allCases {
                for sample in 0..<repetitions {
                    let seed = includeBase
                        ? Seeds.combine(0x43414C4942524154, Seeds.code(for: kind), Seeds.code(for: requested))
                        : Seeds.combine(0x455854454E444544, Seeds.code(for: kind), Seeds.code(for: requested), UInt64(sample))
                    let board = PuzzleGenerator.generate(kind: kind, difficulty: requested, seed: seed)
                    let evidence = LogicalDifficultyCalibration.assess(board, operationLimit: operationLimit)
                    XCTAssertNotEqual(evidence.status, .invalidBoard, "\(kind) \(requested) \(seed)")
                    XCTAssertEqual(evidence.provisionalBand != nil, evidence.status == .measured)
                    XCTAssertLessThanOrEqual(evidence.proofOperations, operationLimit)
                    print("CALIBRATION_V1 \(kind.rawValue) \(requested.rawValue) \(seed) \(evidence.status.rawValue) \(evidence.provisionalBand?.rawValue ?? "none") depth=\(evidence.contradictionDepth ?? -1) decisive=\(evidence.decisiveCells) effort=\(evidence.emptyCells) operations=\(evidence.proofOperations)")
                }
            }
        }
    }
}
