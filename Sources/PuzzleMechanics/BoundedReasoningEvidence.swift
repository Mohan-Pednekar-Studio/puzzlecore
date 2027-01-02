import Foundation

/// Consumer access to exactly the existing neutral proof engine. Apps may
/// reduce the fixed proof budget but never enlarge it through this boundary.
/// Proof evidence is diagnostic; it is not an entitlement, reward or ranking.
extension LogicalDifficultyCalibration {
    public static var ordinaryOperationLimit: Int { maxOperations }
    public static var extendedOperationLimit: Int { 300_000 }

    public static func boundedAssess(_ puzzle: Puzzle, operationLimit: Int) -> Evidence {
        assess(puzzle, operationLimit: min(max(0, operationLimit), ordinaryOperationLimit))
    }

    /// The existing deeper certificate is distinct from ordinary bands.
    /// Exhaustion is preserved; insufficient evidence never becomes a harder
    /// difficulty simply because a consumer requested more work.
    public static func boundedAssessSingular(_ puzzle: Puzzle, operationLimit: Int) -> SingularEvidence {
        assessSingular(puzzle, operationLimit: min(max(0, operationLimit), extendedOperationLimit))
    }
}
