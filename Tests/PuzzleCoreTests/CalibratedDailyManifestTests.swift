@testable import PuzzleMechanics
import XCTest
@testable import PuzzleCore

final class CalibratedDailyManifestTests: XCTestCase {
    func testStableDayScopedRecipeSeedsDoNotDependOnPlayerOrLegacyBoard() {
        let day = DayKey(year:2027,month:1,day:3)
        let seed = CalibratedDailyManifest.sourceSeed(kind:.sudoku,day:day,tier:.beginner)
        XCTAssertEqual(seed,CalibratedDailyManifest.sourceSeed(kind:.sudoku,day:day,tier:.beginner))
        XCTAssertNotEqual(seed,CalibratedDailyManifest.sourceSeed(kind:.sudoku,day:day,tier:.easy))
        XCTAssertNotEqual(seed,CalibratedDailyManifest.sourceSeed(kind:.sudoku,day:day.offset(by:1),tier:.beginner))
        XCTAssertNotEqual(seed,DailyChallenge.seed(for:.sudoku,day:day))
    }

    func testDailyManifestRetriesKeepAvailableCanonicalSeedsAndExactIdentity() throws {
        let day = DayKey(year:2027,month:1,day:3)
        XCTAssertNil(CalibratedDailyManifest.produceForPlayer(day:day,tier:.beginner,player:42,retryOrdinal:-1))
        let first = try XCTUnwrap(CalibratedDailyManifest.produceForPlayer(day:day,tier:.beginner,player:42))
        let retry = try XCTUnwrap(CalibratedDailyManifest.produceForPlayer(day:day,tier:.beginner,player:42,retryOrdinal:1))
        // A retry may certify a previously unavailable family. Any first
        // seed that remains selected must still be the original valid board.
        let firstSeeds = Dictionary(uniqueKeysWithValues:first.entries.map { ($0.family,$0.seed) })
        for entry in retry.entries {
            if let prior = firstSeeds[entry.family] { XCTAssertEqual(entry.seed,prior) }
        }
        XCTAssertEqual(retry.entries.count,DailyChallenge.setSize)
        XCTAssertEqual(first.version,CalibratedPuzzleGenerator.version)
        XCTAssertEqual(first.entries.count,DailyChallenge.setSize)
        for entry in first.entries {
            let board = try XCTUnwrap(first.puzzle(for:entry.family))
            XCTAssertEqual(board.seed,entry.seed)
            XCTAssertEqual(board.difficulty,.beginner)
            XCTAssertTrue(PuzzleValidator.validate(board).isValid)
        }
    }

    func testCosmicManifestCannotPublishWithAnInsufficientCertifiedProfile() {
        // Exact current provisional profile has too few independently
        // qualified Cosmic families for five distinct challenges. A
        // later, genuinely proven expansion may make this test obsolete.
        let count = PuzzleKind.releasedKindsV1.filter { CalibratedPuzzleGenerator.supports(.expert,for:$0) }.count
        if count < DailyChallenge.setSize {
            XCTAssertNil(CalibratedDailyManifest.produce(day:DayKey(year:2027,month:1,day:3),tier:.expert))
        }
        XCTAssertEqual(PuzzleGenerator.currentVersion,1)
    }
}
