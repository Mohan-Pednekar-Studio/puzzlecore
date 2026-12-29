import Foundation

/// Experimental exclusive challenge preparation. Only the currently
/// independently demonstrated deep-proof family is considered. No stored
/// board, fixed seed, normal difficulty case or interactive attempt fallback.
/// This preparation belongs on a prewarming worker, never the UI thread.
public enum CalibratedSingularGenerator {
    public static let version = 2
    package static let demonstratedFamilies: [PuzzleKind] = [.nonogram]

    /// Bounded root-seed search; each candidate's guided search has its own
    /// fixed mutation and operation budget. An unavailable result is not an
    /// admitted challenge and cannot be substituted with an ordinary Cosmic.
    public static func prepare(seed: UInt64, maximumRoots: Int = 32) -> Puzzle? {
        guard (1...32).contains(maximumRoots) else { return nil }
        for ordinal in 0..<maximumRoots {
            let root = ordinal == 0 ? seed : Seeds.combine(0x53494E4750524550,seed,UInt64(ordinal))
            var rng = SeededRandom(seed:root)
            let kind = demonstratedFamilies[rng.int(below:demonstratedFamilies.count)]
            if let found = replay(kind:kind,seed:root) { return found }
        }
        return nil
    }

    /// Exact accepted root seed replay; no advancement on failure. The
    /// exclusive route is identified separately by its versioned provenance.
    public static func replay(kind: PuzzleKind, seed: UInt64) -> Puzzle? {
        guard demonstratedFamilies.contains(kind),
              let found = CalibrationGuidedHighCandidates.search(kind:kind,seed:seed,singular:true) else { return nil }
        let p = found.puzzle
        let recipe = CalibratedPuzzleRecipe(source:.singularGuided,sourceDifficulty:p.difficulty,sourceSeed:p.seed)
        let board = Puzzle(kind:p.kind,difficulty:.expert,seed:seed,size:p.size,
                           givens:p.givens,solution:p.solution,inequalities:p.inequalities,
                           rowClues:p.rowClues,columnClues:p.columnClues,layout:p.layout,cages:p.cages,
                           calibratedRecipe:recipe)
        // The guided search independently checked validity. The exclusive
        // proof is also checked by PuzzleValidator for any imported board.
        return board
    }
}
