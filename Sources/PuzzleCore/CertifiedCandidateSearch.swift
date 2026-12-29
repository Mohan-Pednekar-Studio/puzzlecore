import Foundation

/// A shadow selection primitive, not a production generator version. A
/// candidate provider must be deterministic and bounded for a supplied seed.
/// Proof evidence, not the provider's legacy difficulty parameter, selects a
/// board. No fallback relabels an uncertified board as a requested tier.
enum CertifiedCandidateSearch {
    struct Candidate: Hashable, Sendable {
        let reproductionSeed: UInt64
        let board: Puzzle
        let evidence: LogicalDifficultyCalibration.Evidence

        /// The board and actual game rules do not change; only the versioned
        /// public band and reproducible identity are assigned. This method is
        /// not called by any live selector until qualification is approved.
        func materialized(source: CalibratedPuzzleRecipe.Source) -> Puzzle? {
            guard evidence.status == .measured, let actual = evidence.provisionalBand else { return nil }
            let recipe = CalibratedPuzzleRecipe(source: source, sourceDifficulty: board.difficulty,
                                               sourceSeed: board.seed)
            return Puzzle(kind: board.kind, difficulty: actual, seed: reproductionSeed,
                          size: board.size, givens: board.givens, solution: board.solution,
                          inequalities: board.inequalities, rowClues: board.rowClues,
                          columnClues: board.columnClues, layout: board.layout, cages: board.cages,
                          calibratedRecipe: recipe)
        }
    }

    static func search(kind: PuzzleKind, requested: Difficulty, seed: UInt64,
                       maximumCandidates: Int = 32,
                       candidate: (UInt64) -> Puzzle?) -> Candidate? {
        guard (1...32).contains(maximumCandidates) else { return nil }
        // The first seed is literal so an accepted reproductionSeed replays
        // the same board immediately. Retry seeds are derived from the
        // original requested seed and attempt ordinal deterministically.
        for i in 0..<maximumCandidates {
            let attemptSeed = i == 0 ? seed : Seeds.combine(0x4345525449464945, seed, UInt64(i))
            guard let board = candidate(attemptSeed), board.kind == kind else { continue }
            let evidence = LogicalDifficultyCalibration.assess(board)
            guard evidence.status == .measured, evidence.family == kind, evidence.provisionalBand == requested,
                  PuzzleValidator.validate(board).isValid else { continue }
            return Candidate(reproductionSeed: attemptSeed, board: board, evidence: evidence)
        }
        return nil
    }
}
