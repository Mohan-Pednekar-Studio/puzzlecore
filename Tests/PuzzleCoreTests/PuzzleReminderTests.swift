@testable import PuzzleMechanics
import Foundation
import XCTest
@testable import PuzzleCore

final class PuzzleReminderTests: XCTestCase {
    private func date(_ value: String) -> Date { ISO8601DateFormatter().date(from: value)! }
    private func calendar(_ zone: String) -> Calendar {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: zone)!; return c
    }

    func testDailyEligibilityExcludesLockedClearedSkippedUnaffordableAndExtras() {
        let available = PuzzleReminderPolicy.DailySlot(open: true, cleared: false, precleared: false, accessible: true, affordable: true, resumable: false)
        let resume = PuzzleReminderPolicy.DailySlot(open: true, cleared: false, precleared: false, accessible: true, affordable: false, resumable: true)
        let blocked: [PuzzleReminderPolicy.DailySlot] = [
            .init(open: false, cleared: false, precleared: false, accessible: true, affordable: true, resumable: false),
            .init(open: true, cleared: true, precleared: false, accessible: true, affordable: true, resumable: false),
            .init(open: true, cleared: false, precleared: true, accessible: true, affordable: true, resumable: false),
            .init(open: true, cleared: false, precleared: false, accessible: false, affordable: true, resumable: false),
            .init(open: true, cleared: false, precleared: false, accessible: true, affordable: false, resumable: false)
        ]
        let deadline = date("2026-12-29T00:00:00Z")
        let opportunity = PuzzleReminderPolicy.daily(slots: blocked + [available, resume], expiresAt: deadline)
        XCTAssertEqual(opportunity.count, 2)
        XCTAssertTrue(opportunity.hasResume)
        XCTAssertEqual(PuzzleReminderPolicy.daily(slots: blocked, expiresAt: deadline).count, 0)
    }

    func testActualDailyRowPrefersResumeAndPreservesFiveDistinctMarks() throws {
        let expiry = date("2026-12-29T18:30:00Z")
        let families: [PuzzleKind] = [.latinSquare, .maze, .nonogram, .takuzu, .lightUp]
        func slot(_ kind: PuzzleKind, cleared: Bool = false, skipped: Bool = false,
                  affordable: Bool = true, resume: Bool = false, tier: Difficulty = .easy) -> PuzzleReminderPolicy.DailySlot {
            .init(open: true, cleared: cleared, precleared: skipped, accessible: true,
                  affordable: affordable, resumable: resume, family: kind, difficulty: tier)
        }
        let input = [slot(families[0], cleared: true), slot(families[1]),
                     slot(families[2], skipped: true), slot(families[3], affordable: false, resume: true),
                     slot(families[4], affordable: false)]
        let opportunity = PuzzleReminderPolicy.daily(slots: input, expiresAt: expiry)
        let progress = try XCTUnwrap(opportunity.progress)
        XCTAssertEqual(progress.slots.map(\.family), families)
        XCTAssertEqual(progress.slots.map(\.mark), [.solved, .ready, .skipped, .resume, .unavailable])
        XCTAssertEqual(progress.next?.family, .takuzu)
        XCTAssertEqual(progress.solved, 1)
        XCTAssertEqual(opportunity.count, 2)
        let plan = try XCTUnwrap(PuzzleReminderPolicy.plan(now: date("2026-12-29T06:00:00Z"),
            calendar: calendar("Asia/Kolkata"), enabled: true, authorized: true, daily: opportunity, league: nil))
        XCTAssertTrue(plan.message.contains("Resume: Binary Puzzle"))
        XCTAssertTrue(plan.message.contains("1/5 solved"))
        // Same count, same next, same solved total, but a different icon is solved.
        let changed = [slot(families[0], skipped: true), slot(families[1]),
                       slot(families[2], cleared: true), slot(families[3], affordable: false, resume: true),
                       slot(families[4], affordable: false)]
        let updated = PuzzleReminderPolicy.daily(slots: changed, expiresAt: expiry)
        let replacement = try XCTUnwrap(PuzzleReminderPolicy.plan(now: date("2026-12-29T06:10:00Z"),
            calendar: calendar("Asia/Kolkata"), enabled: true, authorized: true, daily: updated, league: nil))
        XCTAssertEqual(replacement.message, plan.message)
        XCTAssertNotEqual(replacement.visualKey, plan.visualKey)
        XCTAssertNil(PuzzleReminderPolicy.daily(slots: Array(input.dropLast()), expiresAt: expiry).progress)
        XCTAssertNil(PuzzleReminderPolicy.daily(slots: [input[0], input[0], input[2], input[3], input[4]],
                                                expiresAt: expiry).progress)
        let other = families.map { slot($0, tier: .beginner) }
        XCTAssertEqual(PuzzleReminderPolicy.daily(slots: other + input, expiresAt: expiry).progress?.next?.difficulty, .easy)
    }

    func testCombinedSingleLocalDayAndExpiry() {
        let now = date("2026-12-29T06:00:00Z"), cal = calendar("Asia/Kolkata")
        let d = PuzzleReminderOpportunity(count: 3, expiresAt: date("2026-12-29T18:30:00Z"))
        let l = PuzzleReminderOpportunity(count: 1, hasResume: true, expiresAt: date("2026-12-30T00:00:00Z"))
        let p = PuzzleReminderPolicy.plan(now: now, calendar: cal, enabled: true, authorized: true, daily: d, league: l)
        XCTAssertEqual(p?.date, date("2026-12-29T13:00:00Z"))
        XCTAssertEqual(p?.destination, .both)
        XCTAssertNil(PuzzleReminderPolicy.plan(now: now, calendar: cal, enabled: false, authorized: true, daily: d, league: l))
        XCTAssertNil(PuzzleReminderPolicy.plan(now: now, calendar: cal, enabled: true, authorized: false, daily: d, league: l))
        XCTAssertNil(PuzzleReminderPolicy.plan(now: date("2026-12-29T14:00:00Z"), calendar: cal, enabled: true, authorized: true, daily: d, league: l))
        XCTAssertNil(PuzzleReminderPolicy.plan(now: now, calendar: cal, minute: 19*60, enabled: true, authorized: true, lastReservedFire: date("2026-12-29T05:00:00Z"), daily: d, league: l))
        let expired = PuzzleReminderOpportunity(count: 1, expiresAt: date("2026-12-29T12:00:00Z"))
        XCTAssertEqual(PuzzleReminderPolicy.plan(now: now, calendar: cal, enabled: true, authorized: true, daily: d, league: expired)?.destination, .today)
    }

    func testOneWeekendLeagueCatchupStillAllowsDaily() {
        let now = date("2027-01-03T08:00:00Z"), cal = calendar("Asia/Kolkata")
        let d = PuzzleReminderOpportunity(count: 2, expiresAt: date("2027-01-03T18:30:00Z"))
        let l = PuzzleReminderOpportunity(count: 4, expiresAt: date("2027-01-04T00:00:00Z"))
        let prior = date("2027-01-02T13:00:00Z")
        XCTAssertEqual(PuzzleReminderPolicy.plan(now: now, calendar: cal, enabled: true, authorized: true,
            lastLeagueReservedFire: prior, daily: d, league: l)?.destination, .today)
        XCTAssertNil(PuzzleReminderPolicy.plan(now: now, calendar: cal, enabled: true, authorized: true,
            lastLeagueReservedFire: prior, daily: nil, league: l))
        XCTAssertEqual(PuzzleReminderPolicy.plan(now: now, calendar: cal, enabled: true, authorized: true,
            lastLeagueReservedFire: date("2027-01-01T13:00:00Z"), daily: nil, league: l)?.destination, .league)
    }

    func testDSTAndQuietHoursAreCivilTime() {
        let cal = calendar("America/New_York")
        for (now, expected) in [("2027-03-14T12:00:00Z", "2027-03-14T22:30:00Z"), ("2027-11-07T12:00:00Z", "2027-11-07T23:30:00Z")] {
            let available = PuzzleReminderOpportunity(count: 1, expiresAt: date(expected).addingTimeInterval(3600))
            XCTAssertEqual(PuzzleReminderPolicy.plan(now: date(now), calendar: cal, enabled: true, authorized: true, daily: available, league: nil)?.date, date(expected))
        }
        XCTAssertEqual(PuzzleReminderPolicy.clampedMinute(-1), 540)
        XCTAssertEqual(PuzzleReminderPolicy.clampedMinute(1440), 1199)
    }

    func testLeagueRemindsOnlyRealJoinedCurrentWeekAndReleasedSlots() {
        let monday = date("2026-12-28T08:00:00Z"), weekend = date("2027-01-02T08:00:00Z")
        let week = LeagueWeek(containing: DayKey(year: 2026, month: 12, day: 28))
        let entry = WeeklyLeagueEntry(playerKey: 17)
        let ledger = WeeklyLeagueLedger(week: week, league: .asteroid, playerKey: 17, ranked: true)
        XCTAssertNil(PuzzleReminderPolicy.league(ledger: ledger, entry: entry, joined: false, rankedAvailable: true, at: monday))
        XCTAssertNil(PuzzleReminderPolicy.league(ledger: ledger, entry: entry, joined: true, rankedAvailable: false, at: monday))
        let mondayProgress = PuzzleReminderPolicy.league(ledger: ledger, entry: entry, joined: true, rankedAvailable: true, at: monday)
        XCTAssertEqual(mondayProgress?.count, 1)
        XCTAssertEqual(mondayProgress?.progress?.slots.map(\.family), ledger.announced.map(\.family))
        XCTAssertEqual(mondayProgress?.progress?.slots.map(\.mark), [.ready, .waiting, .waiting, .waiting, .waiting])
        XCTAssertEqual(mondayProgress?.progress?.next?.id, 1)
        let tuesday = PuzzleReminderPolicy.league(ledger: ledger, entry: entry, joined: true, rankedAvailable: true,
                                                 at: monday.addingTimeInterval(86400))
        XCTAssertEqual(tuesday?.count, 1)
        XCTAssertEqual(tuesday?.progress?.slots.prefix(2).map(\.mark), [.ready, .ready])
        XCTAssertEqual(tuesday?.progress?.next?.id, 2, "Today's reminder must not label yesterday's still-playable slot as next")
        XCTAssertEqual(PuzzleReminderPolicy.league(ledger: ledger, entry: entry, joined: true, rankedAvailable: true, at: weekend)?.count, 5)
        XCTAssertNil(PuzzleReminderPolicy.league(ledger: ledger, entry: entry, joined: true, rankedAvailable: true, at: date("2027-01-04T00:00:00Z")))
        var played = ledger, receipt = entry
        let slot = played.announced[0]
        for i in 0..<5 {
            let time = monday.timeIntervalSince1970 + Double(i * 2)
            guard let attempt = played.preview(slot, at: time, entry: receipt) else { XCTFail("Expected real attempt"); return }
            XCTAssertTrue(played.start(attempt, at: time, entry: &receipt))
            XCTAssertTrue(PuzzleReminderPolicy.league(ledger: played, entry: receipt, joined: true, rankedAvailable: true, at: Date(timeIntervalSince1970: time))?.hasResume == true)
            XCTAssertTrue(played.abandon(attempt, at: time + 1))
        }
        let exhausted = PuzzleReminderPolicy.league(ledger: played, entry: receipt, joined: true, rankedAvailable: true, at: monday.addingTimeInterval(11))
        XCTAssertEqual(exhausted?.count, 0)
        XCTAssertEqual(exhausted?.progress?.slots.first?.mark, .unavailable)
        XCTAssertNil(exhausted?.progress?.next)
        let singular = WeeklyLeagueLedger(week: week, league: .singularity, playerKey: 17, ranked: true)
        let singularProgress = PuzzleReminderPolicy.league(ledger: singular, entry: entry, joined: true, rankedAvailable: true, at: monday)
        XCTAssertEqual(singularProgress?.progress?.slots.count, 5, "A hidden sixth is never exposed in notification data")
    }
}
