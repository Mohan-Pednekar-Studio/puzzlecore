@testable import PuzzleMechanics
import XCTest
@testable import PuzzleCore

final class WidgetSnapshotTests: XCTestCase {
    private let start = DayKey(year: 2027, month: 1, day: 1)

    private func snapshot(solving days: Int) -> (WidgetSnapshot, [DayKey: DayKey]) {
        let solves = Dictionary(uniqueKeysWithValues: (0..<days).map { (start.offset(by: $0), start.offset(by: $0)) })
        let last = start.offset(by: days - 1)
        let summary = Streak.summary(solves: solves, today: last)
        return (WidgetSnapshot(day: last, playerSeed: 7, level: .beginner, solved: [],
                               streak: summary.current, freezes: summary.freezes, dayDone: summary.todayDone), solves)
    }

    /// A widget left alone shows the streak the app would.
    func testStreakCarriedForwardMatchesTheStreakRules() {
        for days in [1, 3, 7, 8, 15, 40] {
            let (saved, solves) = snapshot(solving: days)
            for later in 1...8 {
                let now = saved.day.offset(by: later)
                XCTAssertEqual(saved.today(on: now).streak, Streak.summary(solves: solves, today: now).current,
                               "\(days) days, \(later) later")
            }
        }
    }

    func testANewDayStartsAtTheFirstLevelWithNothingSolved() {
        var (saved, _) = snapshot(solving: 2)
        saved.level = .medium
        saved.solved = Set(DailyChallenge.kinds(on: saved.day, tier: .medium, player: 7))
        let next = saved.today(on: saved.day.offset(by: 1))
        XCTAssertEqual(next.level, DailyChallenge.tiers[0])
        XCTAssertTrue(next.solved.isEmpty)
        XCTAssertFalse(next.dayDone)
        XCTAssertEqual(next.puzzles.count, DailyChallenge.setSize)
        XCTAssertEqual(next.next, next.puzzles[0])
    }

    func testAPurchaseThatPreclearsLevelsStartsANewDayHigher() {
        var (saved, _) = snapshot(solving: 1)
        saved.newDayLevel = .medium
        let next = saved.today(on: saved.day.offset(by: 1))
        XCTAssertEqual(next.level, .medium)
        XCTAssertEqual(next.puzzles, DailyChallenge.kinds(on: next.day, tier: .medium, player: 7))
    }

    func testTheSameDayKeepsWhatWasSolved() {
        var (saved, _) = snapshot(solving: 1)
        let set = DailyChallenge.kinds(on: saved.day, tier: saved.level, player: 7)
        saved.solved = [set[0]]
        let shown = saved.today(on: saved.day)
        XCTAssertEqual(shown.puzzles, set)
        XCTAssertEqual(shown.solved, [set[0]])
        XCTAssertEqual(shown.next, set[1])
    }

    func testWidgetUsesIssuedCalibratedFamiliesNotNominalSelection() throws {
        let day = DayKey(year:2027,month:1,day:3)
        let manifest = try XCTUnwrap(CalibratedDailyManifest.produceForPlayer(day:day,tier:.beginner,player:42))
        let actual = try XCTUnwrap(manifest.families(for:42))
        let saved = WidgetSnapshot(day:day,playerSeed:42,level:.beginner,solved:[actual[0]],
            streak:3,freezes:1,dayDone:false,issuedFamilies:actual,calibratedNewDay:true)
        let shown = saved.today(on:day)
        XCTAssertEqual(shown.puzzles,actual)
        XCTAssertEqual(shown.solved,[actual[0]])
        XCTAssertEqual(shown.next,actual[1])
        XCTAssertTrue(saved.today(on:day.offset(by:1)).puzzles.isEmpty)
        XCTAssertFalse(saved.today(on:day.offset(by:1)).dayDone)
        XCTAssertEqual(try JSONDecoder().decode(WidgetSnapshot.self,from:JSONEncoder().encode(saved)),saved)
    }

    func testPendingManifestAndV1ToV2MidnightNeverInventFamilies() {
        let day = start
        var saved = WidgetSnapshot(day:day,playerSeed:7,level:.beginner,solved:[],
            streak:3,freezes:1,dayDone:false,calibratedNewDay:true)
        XCTAssertEqual(saved.today(on:day).puzzles,DailyChallenge.kinds(on:day,tier:.beginner,player:7))
        XCTAssertTrue(saved.today(on:day.offset(by:1)).puzzles.isEmpty)
        saved.issuedFamilies = []
        XCTAssertTrue(saved.today(on:day).puzzles.isEmpty)
        XCTAssertNil(saved.today(on:day).next)
        XCTAssertFalse(saved.today(on:day).dayDone)
    }

    func testItSurvivesEncoding() throws {
        let (saved, _) = snapshot(solving: 3)
        XCTAssertEqual(try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(saved)), saved)
    }
}
