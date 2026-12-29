import PuzzleMechanics
import Foundation

/// Versioned mode policy for the calibrated profile. Deliberately not wired
/// into historical Today/Atlas/League/Odyssey recipes. No unsupported tier
/// can leak from solo discovery into a ranked slate.
public enum CalibratedModePolicy {
    public enum Availability: Equatable, Sendable {
        case unsupported
        case available
        case locked(previous: Difficulty)
    }

    /// Mastery follows the actual supported bands, not the position in the
    /// old five-label list. A Solar-start family needs no fabricated Lunar
    /// prerequisite, and a genuine gap does not trap the player.
    public static func atlasAvailability(kind: PuzzleKind, tier: Difficulty,
                                         mastered: Set<Difficulty>) -> Availability {
        let available = CalibratedPuzzleGenerator.availableDifficulties(for: kind)
        guard let index = available.firstIndex(of: tier) else { return .unsupported }
        guard index > 0, !mastered.contains(tier), !mastered.contains(available[index-1]) else { return .available }
        return .locked(previous: available[index-1])
    }

    /// The manifest producer certifies/replays all board seeds first.
    /// Selection is deterministic, but a deficient pool fails closed rather
    /// than silently filling the daily set with incorrect difficulty labels.
    public static func dailyFamilies(tier: Difficulty, day: DayKey, player: UInt64,
                                     certifiedFamilies: Set<PuzzleKind>, count: Int = DailyChallenge.setSize) -> [PuzzleKind]? {
        let eligible = PuzzleKind.releasedKindsV1.filter {
            certifiedFamilies.contains($0) && CalibratedPuzzleGenerator.supports(tier, for: $0)
        }
        guard count > 0, eligible.count >= count else { return nil }
        var rng = SeededRandom(seed: Seeds.combine(0x43414C4441494C59,
            UInt64(bitPattern: Int64(day.dayNumber)), player, Seeds.code(for: tier)))
        let selected = Set(rng.shuffled(eligible).prefix(count))
        return eligible.filter(selected.contains)
    }

    /// The caller supplies the approved V5 slot tier profile and the set of
    /// families whose actual procedural candidates are certified/available.
    /// Preserve slot order and use each family once. Singular is separate
    /// and cannot appear in this ordinary Difficulty list.
    public static func leagueFamilies(tiers: [Difficulty], seed: UInt64,
                                      certifiedFamilies: Set<PuzzleKind>) -> [PuzzleKind]? {
        let pool = PuzzleKind.releasedKindsV1.filter(certifiedFamilies.contains)
        let support = Dictionary(uniqueKeysWithValues: pool.map { family in
            (family,Set(CalibratedPuzzleGenerator.availableDifficulties(for: family)))
        })
        return CalibrationSlateMatcher.distinctFamilies(for: tiers, in: pool, supported: support, seed: seed)
    }

    /// Solo journey planning may choose the actual supported band at or
    /// below its desired intensity, or the family's first band if higher.
    /// The returned band is the real label assigned to the new landing site.
    /// Never use this fallback for competitive selection.
    public static func odysseyBand(kind: PuzzleKind, desired: Difficulty) -> Difficulty? {
        let available = CalibratedPuzzleGenerator.availableDifficulties(for: kind)
        return available.last(where: { $0 <= desired }) ?? available.first
    }
}
