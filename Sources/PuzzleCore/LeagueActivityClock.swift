import PuzzleMechanics
import Foundation

/// Read-only projection of the *already admitted* League try. This never starts,
/// settles, resumes, charges or changes an attempt. The displayed running clock
/// is wall time since Start; score penalties are shown separately, since final
/// scoring also floors against played time.
public struct LeagueActivityClock: Equatable, Sendable {
    public let attempt: LeagueAttempt
    public let openedAt: Date
    public let expiresAt: Date
    public let penaltySeconds: TimeInterval

    /// The caller uses the League's existing civil/UTC calendar for its boundary.
    public static func read(league: LeagueState, today: DayKey, at now: Date,
                            expiresAt: Date, session: GameSession?) -> Self? {
        guard let attempt = league.openAttempt(today: today), attempt.belongs(to: today),
              now.timeIntervalSince1970.isFinite, expiresAt.timeIntervalSince1970.isFinite,
              now < expiresAt, league.elapsed(attempt, at: now.timeIntervalSince1970) != nil else { return nil }
        let opened: TimeInterval?
        if attempt.scored?.weekly != nil {
            opened = league.weeklyLedger?.openedAt
        } else if attempt.scored != nil {
            opened = league.scoredWeek?.day(attempt.day).openedAt
        } else {
            opened = league.day(attempt.day).openedAt
        }
        guard let opened, opened.isFinite, opened <= now.timeIntervalSince1970,
              opened < expiresAt.timeIntervalSince1970 else { return nil }
        // Immediately after Start, the ledger is durable before the first board checkpoint.
        // A missing board is valid then; a conflicting or completed saved board is not.
        if let session, session.completed || session.leagueAttempt != attempt ||
            session.puzzle.id != LeagueRound.puzzleID(for: attempt) { return nil }
        let penalty = session?.undoPenaltySeconds ?? 0
        guard penalty.isFinite, penalty >= 0 else { return nil }
        return Self(attempt: attempt, openedAt: Date(timeIntervalSince1970: opened),
                    expiresAt: expiresAt, penaltySeconds: penalty)
    }
}
