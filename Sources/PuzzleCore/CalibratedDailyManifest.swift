import PuzzleMechanics
import Foundation

/// A fresh procedural day/tier manifest, produced before offering obligations
/// to a player. It contains accepted seeds, not pre-authored puzzle boards.
/// This is a V2 experiment; the existing date-pinned V1 Today history and
/// its active sessions remain unchanged.
public struct CalibratedDailyManifest: Codable, Hashable, Sendable {
    public let version: Int
    public let day: DayKey
    public let tier: Difficulty
    public struct Entry: Codable, Hashable, Sendable {
        public let family: PuzzleKind
        public let seed: UInt64
    }
    /// Canonical order independent of Dictionary hashing, for later
    /// publication and cross-device comparisons.
    public let entries: [Entry]

    private init(day: DayKey, tier: Difficulty, seeds: [PuzzleKind: UInt64]) {
        version = CalibratedPuzzleGenerator.version
        self.day = day
        self.tier = tier
        entries = seeds.keys.sorted { $0.rawValue < $1.rawValue }.map { Entry(family:$0,seed:seeds[$0]!) }
    }

    private func seedMap() -> [PuzzleKind: UInt64]? {
        guard version == CalibratedPuzzleGenerator.version,
              Set(entries.map(\.family)).count == entries.count,
              entries.map(\.family.rawValue) == entries.map(\.family.rawValue).sorted(),
              entries.allSatisfy({ PuzzleKind.releasedKindsV1.contains($0.family) &&
                  CalibratedPuzzleGenerator.supports(tier,for:$0.family) })
        else { return nil }
        return Dictionary(uniqueKeysWithValues:entries.map { ($0.family,$0.seed) })
    }

    /// Deterministic per day, family and actual tier. A player's preference
    /// changes which families they receive, not the shared puzzle for a family.
    static func sourceSeed(kind: PuzzleKind, day: DayKey, tier: Difficulty) -> UInt64 {
        Seeds.combine(0x43414C4441595632, UInt64(bitPattern: Int64(day.dayNumber)),
                      Seeds.code(for: kind), Seeds.code(for: tier))
    }

    /// Run on an offline/prewarming worker, not a UI thread. If the pool is
    /// insufficient, return no manifest rather than a partial or mislabeled
    /// obligation. The V1 schedule remains untouched.
    public static func produce(day: DayKey, tier: Difficulty) -> CalibratedDailyManifest? {
        let pool = PuzzleKind.releasedKindsV1.filter { CalibratedPuzzleGenerator.supports(tier,for:$0) }
        guard pool.count >= DailyChallenge.setSize else { return nil }
        var accepted = [PuzzleKind:UInt64]()
        for kind in pool {
            if let board = CalibratedPuzzleGenerator.prepare(kind: kind,difficulty: tier,
                seed: sourceSeed(kind:kind,day:day,tier:tier)) {
                accepted[kind] = board.seed
            }
        }
        guard accepted.count >= DailyChallenge.setSize else { return nil }
        return .init(day:day,tier:tier,seeds:accepted)
    }

    /// Local prewarming variant: generate only the player's five distinct
    /// families, in deterministic preference order. The seed for a family
    /// prefers the canonical day/tier seed. A retry may choose a different
    /// certified seed only before an unissued manifest exists. Extras can
    /// be generated on demand without affecting the set or rewards.
    public static func produceForPlayer(day:DayKey,tier:Difficulty,player:UInt64,
                                        retryOrdinal:Int = 0) -> CalibratedDailyManifest? {
        guard (0...10_000).contains(retryOrdinal) else { return nil }
        let eligible = PuzzleKind.releasedKindsV1.filter { CalibratedPuzzleGenerator.supports(tier,for:$0) }
        guard eligible.count >= DailyChallenge.setSize else { return nil }
        var rng = SeededRandom(seed: Seeds.combine(0x43414C4441494C59,
            UInt64(bitPattern:Int64(day.dayNumber)),player,Seeds.code(for:tier)))
        let ordered = rng.shuffled(eligible)
        var accepted = [PuzzleKind:UInt64]()
        for family in ordered {
            let initial = sourceSeed(kind:family,day:day,tier:tier)
            // A failed unissued day can request a new bounded source rather
            // than running exactly the failed deterministic search again.
            // Keep the first valid canonical board whenever it exists.
            let initialBoard = CalibratedPuzzleGenerator.prepare(kind:family,difficulty:tier,seed:initial)
            let board = initialBoard ?? (retryOrdinal > 0
                ? CalibratedPuzzleGenerator.prepare(kind:family,difficulty:tier,
                    seed:Seeds.combine(initial,0x5245545259,UInt64(retryOrdinal))) : nil)
            if let board {
                accepted[family] = board.seed
                if accepted.count == DailyChallenge.setSize { break }
            }
        }
        guard accepted.count == DailyChallenge.setSize else { return nil }
        return .init(day:day,tier:tier,seeds:accepted)
    }

    public func extraPuzzle(for family: PuzzleKind) -> Puzzle? {
        guard let seeds = seedMap(), seeds[family] == nil,
              PuzzleKind.releasedKindsV1.contains(family),
              CalibratedPuzzleGenerator.supports(tier,for:family)
        else { return nil }
        return CalibratedPuzzleGenerator.generate(kind:family,difficulty:tier,
            seed:Self.sourceSeed(kind:family,day:day,tier:tier))
    }

    /// Every published manifest must have the requested number of certified
    /// families and must replay the identical accepted boards. Future profile
    /// versions require their own explicitly pinned manifest decoder.
    public func families(for player: UInt64) -> [PuzzleKind]? {
        guard let seeds = seedMap() else { return nil }
        return CalibratedModePolicy.dailyFamilies(tier:tier,day:day,player:player,
                                                  certifiedFamilies:Set(seeds.keys))
    }

    public func puzzle(for family: PuzzleKind) -> Puzzle? {
        guard let seed = seedMap()?[family] else { return nil }
        return CalibratedPuzzleGenerator.replay(kind:family,difficulty:tier,seed:seed)
    }
}
