import PuzzleMechanics
import Foundation

/// A voluntary, device-local presentation feature. This policy cannot start an
/// attempt, spend Photons, claim progress or modify a competitive ledger.
public enum PuzzleReminderReleasePolicy {
    public static let publicEnabled = false
}

/// Display-only state. The status is derived from actual issued/announced slots,
/// not inferred from a count, payment or invented family.
public enum PuzzleProgressMark: String, Hashable, Sendable {
    case solved, ready, resume, skipped, waiting, unavailable
    public var label: String {
        switch self {
        case .solved: "Solved"
        case .ready: "Ready"
        case .resume: "Resume"
        case .skipped: "Skipped"
        case .waiting: "Not yet available"
        case .unavailable: "Unavailable"
        }
    }
    public var actionable: Bool { self == .ready || self == .resume }
}

public struct PuzzleReminderProgress: Hashable, Sendable {
    public struct Slot: Hashable, Sendable, Identifiable {
        public let id: Int
        public let family: PuzzleKind
        public let difficulty: Difficulty?
        public let mark: PuzzleProgressMark
        public init(id: Int, family: PuzzleKind, difficulty: Difficulty?, mark: PuzzleProgressMark) {
            self.id = id; self.family = family; self.difficulty = difficulty; self.mark = mark
        }
    }
    public let isLeague: Bool
    public let slots: [Slot]
    /// League reminders may prioritize today's released slot while still showing
    /// older released, genuinely playable puzzles as ready rather than locked.
    public let nextID: Int?
    public init(isLeague: Bool, slots: [Slot], nextID: Int? = nil) {
        self.isLeague = isLeague; self.slots = slots; self.nextID = nextID
    }
    public var next: Slot? {
        if let nextID { return slots.first { $0.id == nextID && $0.mark.actionable } }
        return slots.first { $0.mark == .resume } ?? slots.first { $0.mark == .ready }
    }
    public var solved: Int { slots.filter { $0.mark == .solved }.count }
    public var title: String {
        if isLeague { return "League" }
        if let difficulty = next?.difficulty { return "Daily · \(difficulty.displayName)" }
        return "Daily"
    }
    public var nextText: String? {
        guard let next else { return nil }
        return "\(next.mark == .resume ? "Resume" : "Next"): \(next.family.displayName)"
    }
    /// Stable, non-identifying visual fingerprint for same-request replacement.
    public var visualKey: String {
        (isLeague ? "league:" : "daily:") + "\(next?.id ?? 0):" + slots.map {
            "\($0.id):\($0.family.rawValue):\($0.difficulty?.rawValue ?? "singular"):\($0.mark.rawValue)"
        }.joined(separator: ",")
    }
}

public struct PuzzleReminderOpportunity: Hashable, Sendable {
    public let count: Int
    public let hasResume: Bool
    /// Absolute deadline of this known opportunity; never schedule after it.
    public let expiresAt: Date
    public let progress: PuzzleReminderProgress?

    public init(count: Int, hasResume: Bool = false, expiresAt: Date, progress: PuzzleReminderProgress? = nil) {
        self.count = max(0, count); self.hasResume = hasResume; self.expiresAt = expiresAt
        self.progress = progress
    }

    public func isActionable(at date: Date) -> Bool { count > 0 && date < expiresAt }
}

public enum PuzzleReminderPolicy {
    public static let defaultMinute = 18 * 60 + 30
    public static let quietStart = 9 * 60
    public static let quietEnd = 20 * 60

    public struct DailySlot: Sendable {
        public let open: Bool, cleared: Bool, precleared: Bool, accessible: Bool, affordable: Bool, resumable: Bool
        public let family: PuzzleKind?
        public let difficulty: Difficulty?
        public init(open: Bool, cleared: Bool, precleared: Bool, accessible: Bool,
                    affordable: Bool, resumable: Bool, family: PuzzleKind? = nil, difficulty: Difficulty? = nil) {
            self.family = family; self.difficulty = difficulty
            self.open = open; self.cleared = cleared; self.precleared = precleared
            self.accessible = accessible; self.affordable = affordable; self.resumable = resumable
        }
        var actionable: Bool { open && !cleared && !precleared && accessible && (affordable || resumable) }
        var mark: PuzzleProgressMark {
            if cleared { return .solved }
            if precleared { return .skipped }
            if actionable { return resumable ? .resume : .ready }
            return open ? .unavailable : .waiting
        }
    }

    /// Only the primary, actually eligible slots count. Neither paid skips nor optional
    /// extra puzzles create an obligation. A started slot remains resumable without a debit.
    public static func daily(slots: [DailySlot], expiresAt: Date) -> PuzzleReminderOpportunity {
        let available = slots.filter(\.actionable)
        let chosen = available.first(where: \.resumable) ?? available.first
        var progress: PuzzleReminderProgress?
        if let tier = chosen?.difficulty {
            let row = slots.filter { $0.difficulty == tier }
            let families = row.compactMap(\.family)
            // Never invent missing or duplicated families for a calibrated manifest.
            if row.count == DailyChallenge.setSize, families.count == row.count,
               Set(families).count == row.count {
                progress = .init(isLeague: false, slots: row.enumerated().compactMap { index, slot in
                    slot.family.map { .init(id: index + 1, family: $0, difficulty: tier, mark: slot.mark) }
                })
            }
        }
        return .init(count: available.count, hasResume: available.contains(where: \.resumable),
                     expiresAt: expiresAt, progress: progress)
    }

    /// Current weekday's newly released puzzle, or remaining released slots on the weekend.
    /// A genuine open unsolved attempt can always be resumed; practice and unjoined players
    /// never create an OS notification, even if their local preview has a ledger.
    public static func league(ledger: WeeklyLeagueLedger?, entry: WeeklyLeagueEntry?, joined: Bool,
                              rankedAvailable: Bool, at date: Date) -> PuzzleReminderOpportunity? {
        guard rankedAvailable, joined, let ledger, let entry, ledger.isRanked, ledger.isValid,
              ledger.playerKey == entry.playerKey,
              let day = WeeklyLeaguePolicy.utcDay(at: date.timeIntervalSince1970), ledger.week.contains(day) else { return nil }
        let active = ledger.openAttempt
        let slots = ledger.announced.filter { slot in
            guard !ledger.completedSlots.contains(slot.number), slot.releasedOn <= day else { return false }
            if let active { return active.slot == slot }
            guard day.isoWeekday >= 6 || slot.releasedOn == day || slot.number == 6 else { return false }
            return ledger.available(slot, at: date.timeIntervalSince1970, entry: entry)
        }
        let weekEnd = CanonicalCalendar.globalLeague.boundary(of: ledger.week.next.monday)
        // A weekday notification cannot outlive its released-day context.
        let dayEnd = CanonicalCalendar.globalLeague.boundary(of: day.offset(by: 1))
        let ready = Set(slots.map(\.number))
        let progress = PuzzleReminderProgress(isLeague: true, slots: ledger.announced.map { slot in
            let mark: PuzzleProgressMark
            if ledger.completedSlots.contains(slot.number) { mark = .solved }
            else if ready.contains(slot.number) { mark = active?.slot == slot ? .resume : .ready }
            else if slot.releasedOn > day { mark = .waiting }
            else if ledger.remaining(for: slot, entry: entry) == 0 { mark = .unavailable }
            else if ledger.available(slot, at: date.timeIntervalSince1970, entry: entry) { mark = .ready }
            else { mark = .unavailable }
            return .init(id: slot.number, family: slot.family, difficulty: slot.tier.difficulty, mark: mark)
        }, nextID: slots.first?.number ?? 0)
        return .init(count: slots.count, hasResume: active != nil && !slots.isEmpty,
                     expiresAt: min(weekEnd, dayEnd), progress: progress)
    }

    public enum Destination: String, Codable, Hashable, Sendable { case today, league, both }

    public struct Plan: Hashable, Sendable {
        public let date: Date
        public let day: DayKey
        public let destination: Destination
        public let hasResume: Bool
        public let progress: [PuzzleReminderProgress]
        public var visualKey: String { progress.map(\.visualKey).joined(separator: "|") }

        public var message: String {
            if !progress.isEmpty, progress.count == (destination == .both ? 2 : 1),
               progress.allSatisfy({ $0.next != nil }) {
                return progress.compactMap { row in
                    row.nextText.map { "\(row.title) · \($0) (\(row.solved)/\(row.slots.count) solved)" }
                }.joined(separator: "\n")
            }
            return switch destination {
            case .today: hasResume ? "Your Daily puzzle is ready to resume." : "Today's puzzles are here whenever you're ready."
            case .league: hasResume ? "Your League puzzle is ready to resume." : "A League puzzle is available when you have time."
            case .both: "Daily and League puzzles are available when you have time."
            }
        }
    }

    public static func clampedMinute(_ minute: Int) -> Int { min(quietEnd - 1, max(quietStart, minute)) }

    /// One shot, on the current local civil day only. Never manufacture a future day's
    /// eligibility or roll an expired request forward. Using the real Gregorian calendar
    /// with the current timezone preserves local civil time at DST boundaries.
    public static func plan(now: Date, calendar input: Calendar = .current, minute: Int = defaultMinute,
                            enabled: Bool, authorized: Bool, lastReservedFire: Date? = nil,
                            lastLeagueReservedFire: Date? = nil, daily: PuzzleReminderOpportunity?, league: PuzzleReminderOpportunity?) -> Plan? {
        guard enabled, authorized else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = input.timeZone
        let day = DayKey(date: now, calendar: calendar)
        if let lastReservedFire, lastReservedFire <= now,
           DayKey(date: lastReservedFire, calendar: calendar) == day { return nil }
        let time = clampedMinute(minute)
        let start = calendar.startOfDay(for: now)
        guard let fire = calendar.date(bySettingHour: time / 60, minute: time % 60, second: 0,
                                       of: start, matchingPolicy: .strict, repeatedTimePolicy: .first, direction: .forward),
              fire > now, DayKey(date: fire, calendar: calendar) == day else { return nil }
        let d = daily?.isActionable(at: fire) == true
        var l = league?.isActionable(at: fire) == true
        if let prior = lastLeagueReservedFire, prior <= now,
           let leagueDay = WeeklyLeaguePolicy.utcDay(at: fire.timeIntervalSince1970),
           let priorDay = WeeklyLeaguePolicy.utcDay(at: prior.timeIntervalSince1970),
           leagueDay.isoWeekday >= 6, priorDay.isoWeekday >= 6,
           LeagueWeek(containing: leagueDay) == LeagueWeek(containing: priorDay) { l = false }
        guard d || l else { return nil }
        return .init(date: fire, day: day, destination: d && l ? .both : d ? .today : .league,
                     hasResume: (d && daily?.hasResume == true) || (l && league?.hasResume == true),
                     progress: [d ? daily?.progress : nil, l ? league?.progress : nil].compactMap { $0 })
    }
}
