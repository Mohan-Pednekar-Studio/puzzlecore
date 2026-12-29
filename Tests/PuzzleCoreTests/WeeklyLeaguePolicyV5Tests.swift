@testable import PuzzleMechanics
import XCTest
@testable import PuzzleCore

final class WeeklyLeaguePolicyV5Tests: XCTestCase {
    private let week = LeagueWeek(containing: DayKey(year:2027,month:1,day:4))

    func testEveryLeagueCanAnnounceFiveActualDistinctFamilyBands() throws {
        for league in League.allCases {
            let slots = try XCTUnwrap(WeeklyLeaguePolicyV5.announced(week:week,league:league))
            XCTAssertEqual(slots.count,5)
            XCTAssertEqual(Set(slots.map(\.family)).count,5)
            for slot in slots { XCTAssertTrue(CalibratedPuzzleGenerator.supports(slot.tier.difficulty!,for:slot.family)) }
            XCTAssertEqual(Optional(slots),WeeklyLeaguePolicyV5.announced(week:week,league:league))
        }
        XCTAssertEqual(WeeklyLeaguePolicy.version,4)
    }

    func testPreviewLeagueMovesAndInactivityKeepCalibratedPolicy() throws {
        var state = LeagueState()
        state.devUseCalibratedWeeklyLeagues(today:week.monday,playerKey:17)
        XCTAssertEqual(state.weeklyLedger?.version,WeeklyLeaguePolicyV5.version)
        for league in [League.planet,.quasar,.singularity,.pulsar] {
            state.devSetLeague(league)
            XCTAssertEqual(state.weeklyLedger?.league,league)
            XCTAssertEqual(state.weeklyLedger?.version,WeeklyLeaguePolicyV5.version)
            XCTAssertEqual(state.weeklyLedger?.announced, WeeklyLeaguePolicyV5.announced(week:week,league:league))
        }
        XCTAssertFalse(state.prepareCanonicalWeekly(today:week.monday,playerKey:17))
        _ = state.settle(today:week.next.monday)
        XCTAssertEqual(state.weeklyLedger?.version,WeeklyLeaguePolicyV5.version)
        XCTAssertEqual(state.weeklyLedger?.week,week.next)
        var historical = LeagueState()
        historical.devUseWeeklyLeagues(today:week.monday,playerKey:17)
        historical.devSetLeague(.planet)
        XCTAssertEqual(historical.weeklyLedger?.version,WeeklyLeaguePolicy.version)
    }

    func testSixthDescriptorRemainsHiddenUntilAllFirstFiveAreComplete() {
        XCTAssertNil(WeeklyLeaguePolicyV5.singularSlot(week:week,league:.singularity,completed:[1,2,3,4],ranked:true))
        XCTAssertNil(WeeklyLeaguePolicyV5.singularSlot(week:week,league:.singularity,completed:Set(1...5),ranked:false))
        let six = WeeklyLeaguePolicyV5.singularSlot(week:week,league:.singularity,completed:Set(1...5),ranked:true)
        XCTAssertEqual(six?.number,6)
        XCTAssertEqual(six?.tier,.singular)
        XCTAssertEqual(six?.family,.nonogram)
    }

    func testOrdinaryPreparationIsVersionedAndActualBandNotNominalLabel() throws {
        let slot = try XCTUnwrap(WeeklyLeaguePolicyV5.announced(week:week,league:.asteroid)?.first)
        let attempt = try XCTUnwrap(WeeklyLeaguePolicyV5.prepareAttempt(week:week,league:.asteroid,slot:slot,playerKey:17,
             ordinal:1,completed:[],ranked:true))
        XCTAssertEqual(attempt.version,5)
        XCTAssertEqual(attempt.generatorVersion,2)
        XCTAssertEqual(attempt.puzzle.difficulty,.beginner)
        XCTAssertTrue(PuzzleValidator.validate(attempt.puzzle).isValid)
        XCTAssertEqual(attempt.reference,LeagueScoring.reference(for:attempt.puzzle))
        XCTAssertEqual(Optional(attempt),WeeklyLeaguePolicyV5.prepareAttempt(week:week,league:.asteroid,slot:slot,playerKey:17,
             ordinal:1,completed:[],ranked:true))
    }
    func testV5PreparesWithoutSpendingAndCannotStartUnprepared() throws {
        var ledger = WeeklyLeagueLedger(week:week,league:.asteroid,playerKey:22,ranked:false,
                                        policyVersion:WeeklyLeaguePolicyV5.version)
        let entry = WeeklyLeagueEntry(playerKey:22)
        var mutableEntry = entry
        let slot = try XCTUnwrap(ledger.announced.first)
        let now = Double(week.monday.dayNumber)*86_400+1
        XCTAssertTrue(ledger.isValid)
        XCTAssertNil(ledger.preview(slot,at:now,entry:entry))
        XCTAssertTrue(ledger.attempts.isEmpty)
        XCTAssertTrue(ledger.prepare(slot,entry:entry))
        XCTAssertTrue(ledger.attempts.isEmpty)
        XCTAssertTrue(ledger.isValid)
        let prepared = try XCTUnwrap(ledger.preview(slot,at:now,entry:entry))
        let attempt = LeagueAttempt(scored:.init(weekly:prepared))
        XCTAssertTrue(prepared.puzzle.id.hasPrefix("v2-"))
        XCTAssertEqual(attempt.scored?.puzzleID,prepared.puzzle.id)
        XCTAssertEqual(LeagueRound.puzzleID(for:attempt),prepared.puzzle.id)
        XCTAssertEqual(LeagueRound.puzzle(for:attempt).id,prepared.puzzle.id)
        XCTAssertTrue(ledger.start(prepared,at:now,entry:&mutableEntry))
        XCTAssertEqual(ledger.attempts[slot.number],1)
        XCTAssertEqual(ledger.openAttempt,prepared)
        XCTAssertTrue(ledger.isValid)
        XCTAssertTrue(ledger.abandon(prepared,at:now+10))
        XCTAssertNil(ledger.preview(slot,at:now+10,entry:mutableEntry))
        XCTAssertEqual(ledger.attempts[slot.number],1)
    }
}
