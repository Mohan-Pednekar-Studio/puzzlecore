@testable import PuzzleMechanics
import XCTest
@testable import PuzzleCore

final class CalibratedModePolicyTests: XCTestCase {
    func testAtlasUsesActualPredecessorAndDoesNotInventMissingLevels() {
        XCTAssertEqual(CalibratedModePolicy.atlasAvailability(kind: .loneNumbers, tier: .easy, mastered: []),.available)
        XCTAssertEqual(CalibratedModePolicy.atlasAvailability(kind: .loneNumbers, tier: .beginner, mastered: []),.unsupported)
        XCTAssertEqual(CalibratedModePolicy.atlasAvailability(kind: .takuzu, tier: .medium, mastered: []),.locked(previous: .beginner))
        XCTAssertEqual(CalibratedModePolicy.atlasAvailability(kind: .takuzu, tier: .medium, mastered: [.beginner]),.available)
        XCTAssertEqual(CalibratedModePolicy.atlasAvailability(kind: .maze, tier: .expert, mastered: [.easy]),.unsupported)
    }

    func testDailyAndLeagueNeverSubstituteUnsupportedFamilies() {
        let all = Set(PuzzleKind.releasedKindsV1)
        let day = DayKey(year: 2027,month: 1,day: 1)
        let daily = CalibratedModePolicy.dailyFamilies(tier:.beginner,day:day,player:42,certifiedFamilies:all)
        XCTAssertEqual(daily?.count,DailyChallenge.setSize)
        XCTAssertEqual(daily,CalibratedModePolicy.dailyFamilies(tier:.beginner,day:day,player:42,certifiedFamilies:all))
        XCTAssertTrue(daily?.allSatisfy { CalibratedPuzzleGenerator.supports(.beginner,for:$0) } == true)
        // A deliberately incomplete certified pool must fail, even if the
        // catalogue eventually contains additional Cosmic-capable families.
        let deficient: Set<PuzzleKind> = [.maze,.sudoku]
        XCTAssertNil(CalibratedModePolicy.dailyFamilies(tier:.expert,day:day,player:42,certifiedFamilies:deficient))
        XCTAssertNil(CalibratedModePolicy.leagueFamilies(tiers:[.expert,.expert,.expert,.expert,.expert],seed:42,certifiedFamilies:deficient))
        let tiers = [Difficulty.beginner,.beginner,.easy,.medium,.hard]
        let league = CalibratedModePolicy.leagueFamilies(tiers:tiers,seed:42,certifiedFamilies:all)
        XCTAssertEqual(league?.count,5)
        if let league {
            XCTAssertEqual(Set(league).count,5)
            for (tier,family) in zip(tiers,league) { XCTAssertTrue(CalibratedPuzzleGenerator.supports(tier,for:family)) }
        }
    }

    func testOdysseyActuallyLabelsTheBandItCanSupply() {
        XCTAssertEqual(CalibratedModePolicy.odysseyBand(kind:.loneNumbers,desired:.beginner),.easy)
        XCTAssertEqual(CalibratedModePolicy.odysseyBand(kind:.maze,desired:.expert),.easy)
        XCTAssertEqual(CalibratedModePolicy.odysseyBand(kind:.takuzu,desired:.easy),.beginner)
        for family in PuzzleKind.allCases {
            for goal in Difficulty.allCases {
                let chosen = CalibratedModePolicy.odysseyBand(kind:family,desired:goal)
                XCTAssertTrue(chosen.map { CalibratedPuzzleGenerator.supports($0,for:family) } == true)
            }
        }
    }
}
