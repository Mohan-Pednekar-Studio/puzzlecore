@testable import PuzzleMechanics
import Foundation
import XCTest
@testable import PuzzleCore

final class LeagueActivityClockTests: XCTestCase {
    private let day = DayKey(year: 2026, month: 12, day: 28)
    private var opened: Date { CanonicalCalendar.globalLeague.boundary(of: day).addingTimeInterval(120) }
    private var closes: Date { CanonicalCalendar.globalLeague.boundary(of: day.offset(by: 1)) }

    func testPreviewAndUnopenedTryAreNotRunningActivities() throws {
        var league = LeagueState()
        league.join(today: day)
        XCTAssertNil(LeagueActivityClock.read(league: league, today: day, at: opened, expiresAt: closes, session: nil))
        let attempt = try XCTUnwrap(league.startAttempt(today: day))
        XCTAssertEqual(league.openAttempt(today: day), attempt)
        XCTAssertNil(LeagueActivityClock.read(league: league, today: day, at: opened, expiresAt: closes, session: nil))
        league.markOpened(attempt, at: opened.timeIntervalSince1970)
        let before = league
        let first = try XCTUnwrap(LeagueActivityClock.read(league: league, today: day, at: opened, expiresAt: closes, session: nil))
        let later = try XCTUnwrap(LeagueActivityClock.read(league: league, today: day, at: opened.addingTimeInterval(75), expiresAt: closes, session: nil))
        XCTAssertEqual(first, later, "Only the OS presentation clock moves each second")
        XCTAssertEqual(first.openedAt, opened)
        XCTAssertEqual(first.attempt, attempt)
        XCTAssertEqual(league, before, "Projection must not consume another try")
        XCTAssertNil(LeagueActivityClock.read(league: league, today: day, at: opened.addingTimeInterval(-1), expiresAt: closes, session: nil))
        XCTAssertNil(LeagueActivityClock.read(league: league, today: day, at: closes, expiresAt: closes, session: nil))
        XCTAssertNil(LeagueActivityClock.read(league: league, today: day.offset(by: 1), at: closes, expiresAt: closes.addingTimeInterval(86_400), session: nil))
    }

    func testUndoPenaltyIsSeparateAndAttemptReplacementInvalidatesOldBoard() throws {
        var league = LeagueState()
        league.join(today: day)
        let attempt = try XCTUnwrap(league.startAttempt(today: day))
        league.markOpened(attempt, at: opened.timeIntervalSince1970)
        let puzzle = LeagueRound.puzzle(for: attempt)
        var session = GameSession(puzzle: puzzle, leagueAttempt: attempt)
        let cells = puzzle.givens.indices.filter { puzzle.givens[$0] == nil }
        XCTAssertGreaterThanOrEqual(cells.count, 3)
        for cell in cells.prefix(3) { XCTAssertTrue(session.set(cell, to: puzzle.solution[cell])) }
        _ = session.undo()
        _ = session.undo()
        let clock = try XCTUnwrap(LeagueActivityClock.read(league: league, today: day, at: opened.addingTimeInterval(30), expiresAt: closes, session: session))
        XCTAssertEqual(clock.openedAt, opened)
        XCTAssertEqual(clock.penaltySeconds, session.undoPenaltySeconds)
        XCTAssertGreaterThan(clock.penaltySeconds, 0)
        let solo = GameSession(puzzle: puzzle)
        XCTAssertNil(LeagueActivityClock.read(league: league, today: day, at: opened, expiresAt: closes, session: solo))
        let next = try XCTUnwrap(league.startAttempt(today: day))
        league.markOpened(next, at: opened.addingTimeInterval(45).timeIntervalSince1970)
        XCTAssertNil(LeagueActivityClock.read(league: league, today: day, at: opened.addingTimeInterval(46), expiresAt: closes, session: session))
        XCTAssertEqual(LeagueActivityClock.read(league: league, today: day, at: opened.addingTimeInterval(46), expiresAt: closes, session: nil)?.attempt, next)
        XCTAssertTrue(league.recordSolve(next, at: opened.addingTimeInterval(50).timeIntervalSince1970, played: 5, aided: false, today: day))
        XCTAssertNil(LeagueActivityClock.read(league: league, today: day, at: opened.addingTimeInterval(50), expiresAt: closes, session: nil))
    }

    func testWeeklyTryRunsThroughMidnightButNotWeekExpiryOrAbandonment() throws {
        let week = LeagueWeek(containing: DayKey(year: 2027, month: 1, day: 4))
        let start = CanonicalCalendar.globalLeague.boundary(of: week.monday).addingTimeInterval(2)
        let end = CanonicalCalendar.globalLeague.boundary(of: week.next.monday)
        var league = LeagueState()
        league.devUseWeeklyLeagues(today: week.monday, playerKey: 7)
        let ledger = try XCTUnwrap(league.weeklyLedger)
        let entry = try XCTUnwrap(league.weeklyEntry)
        let weekly = try XCTUnwrap(ledger.preview(ledger.announced[0], at: start.timeIntervalSince1970, entry: entry))
        let attempt = LeagueAttempt(scored: .init(weekly: weekly))
        XCTAssertTrue(league.startScoredAttempt(attempt, today: week.monday, at: start.timeIntervalSince1970))
        let later = start.addingTimeInterval(86_400)
        let current = CanonicalCalendar.globalLeague.day(at: later)
        let clock = try XCTUnwrap(LeagueActivityClock.read(league: league, today: current, at: later, expiresAt: end, session: nil))
        XCTAssertEqual(clock.openedAt, start)
        XCTAssertEqual(clock.attempt, attempt)
        XCTAssertNil(LeagueActivityClock.read(league: league, today: week.next.monday, at: end, expiresAt: end, session: nil))
        XCTAssertTrue(league.abandonScoredAttempt(attempt, at: later.timeIntervalSince1970))
        XCTAssertNil(LeagueActivityClock.read(league: league, today: current, at: later, expiresAt: end, session: nil))
    }
}
