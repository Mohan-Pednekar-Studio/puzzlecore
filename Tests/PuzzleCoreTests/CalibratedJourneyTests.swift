@testable import PuzzleMechanics
import Foundation
import XCTest
@testable import PuzzleCore

final class CalibratedJourneyTests: XCTestCase {
    func testNewCosmosUsesOnlyActualSupportedLandingBandsWithoutReinterpretingV3() throws {
        let start: Int64 = 1798416000
        let old = ExpeditionCosmos(id:.journeyV3(started:start,galaxy:0))
        let id = ExpeditionCosmos.ID.journeyV4(started:start,galaxy:0)
        let fresh = ExpeditionCosmos(id:id)
        XCTAssertFalse(fresh.kinds.isEmpty)
        XCTAssertNotEqual(old.packID(for:.sudoku),fresh.packID(for:.sudoku))
        for kind in fresh.kinds {
            let tiers = fresh.siteDifficulties(for:kind)
            XCTAssertFalse(tiers.isEmpty)
            XCTAssertTrue(tiers.allSatisfy { CalibratedPuzzleGenerator.supports($0,for:kind) })
            XCTAssertEqual(ExpeditionCosmos.ID.parse(packID:fresh.packID(for:kind))?.id,id)
        }
        XCTAssertEqual(Set(fresh.kinds.flatMap { fresh.siteDifficulties(for:$0) }),Set(Difficulty.allCases))
        XCTAssertTrue((14_400...21_700).contains(fresh.estimatedWorkSeconds))
        let anomaly = try XCTUnwrap(JourneyAnomaly.pack(for:id)?.level(0))
        XCTAssertTrue(anomaly.usesCalibratedRecipe)
        XCTAssertTrue(CalibratedPuzzleGenerator.supports(anomaly.difficulty,for:anomaly.kind))
    }

    func testCalibratedInitialMapHasNewIdentityAndActualPlayableSeed() throws {
        let initial = ExpeditionCosmos(id:.calibratedCuratedV4)
        XCTAssertTrue(initial.id.isInitial)
        for kind in initial.kinds {
            XCTAssertTrue(initial.siteDifficulties(for:kind).allSatisfy {
                CalibratedPuzzleGenerator.supports($0,for:kind)
            })
        }
        let pack = try XCTUnwrap(initial.pack(for:.towerOfHanoi))
        let level = try XCTUnwrap(pack.level(0))
        let puzzle = try XCTUnwrap(level.resolvedPuzzle())
        XCTAssertEqual(puzzle.difficulty,level.difficulty)
        XCTAssertTrue(PuzzleValidator.validate(puzzle).isValid)
        XCTAssertEqual(Optional(puzzle),level.resolvedPuzzle())
        XCTAssertTrue(level.usesCalibratedRecipe)
    }

    func testCalibratedCollectionsUseOnlyActualBandsAndNewProceduralIdentities() throws {
        let catalog = PackCatalog.bundled
        for base in catalog.packs {
            let first = try XCTUnwrap(catalog.collection(baseID:base.id,cycle:0,calibrated:true))
            let next = try XCTUnwrap(catalog.collection(baseID:base.id,cycle:1,calibrated:true))
            XCTAssertEqual(first.levels.count,base.levels.count)
            XCTAssertEqual(first.name,base.name)
            XCTAssertEqual(catalog.pack(id:first.id),first)
            XCTAssertEqual(WorldCollectionID.parse(first.id)?.version,2)
            XCTAssertEqual(WorldCollectionID.parse(first.id)?.cycle,0)
            XCTAssertNotEqual(first.id,base.id)
            XCTAssertTrue(first.levels.allSatisfy { $0.usesCalibratedRecipe &&
                CalibratedPuzzleGenerator.supports($0.difficulty,for:$0.kind) })
            XCTAssertTrue(zip(first.levels,next.levels).allSatisfy { pair in pair.0.seed != pair.1.seed })
            XCTAssertEqual(catalog.activeCollection(baseID:base.id,calibrated:true,solved:{ _ in [] }),first)
            XCTAssertEqual(catalog.activeCollection(baseID:base.id,calibrated:true,solved:{
                $0 == first.id ? Set(first.levels.indices) : []
            }),next)
            XCTAssertEqual(catalog.collection(baseID:base.id,cycle:0),base)
        }
        let first = try XCTUnwrap(catalog.collection(baseID:"lo-shu",cycle:0,calibrated:true)?.level(0))
        let board = try XCTUnwrap(first.resolvedPuzzle())
        XCTAssertTrue(PuzzleValidator.validate(board).isValid)
        XCTAssertEqual(board.difficulty,first.difficulty)
    }

    func testIssuedLegacyCollectionFinishesAndRemainsInMixedRecipeArchive() throws {
        let catalog = PackCatalog.bundled
        let legacy = try XCTUnwrap(catalog.pack(id:"lo-shu"))
        let fresh = try XCTUnwrap(catalog.collection(baseID:legacy.id,cycle:1,calibrated:true))
        // An open unsolved level is also an issued collection.
        XCTAssertEqual(catalog.activeCollection(baseID:legacy.id,calibrated:true,
            issued:{ $0 == legacy.id },solved:{ _ in [] }),legacy)
        var solved = [legacy.id:Set([0])]
        XCTAssertEqual(catalog.activeCollection(baseID:legacy.id,calibrated:true,solved:{ solved[$0] ?? [] }),legacy)
        solved[legacy.id] = Set(legacy.levels.indices)
        XCTAssertEqual(catalog.activeCollection(baseID:legacy.id,calibrated:true,solved:{ solved[$0] ?? [] }),fresh)
        XCTAssertEqual(catalog.collectionForProgress(baseID:legacy.id,cycle:0,calibrated:true,
            issued:{ !(solved[$0] ?? []).isEmpty }),legacy)
        XCTAssertEqual(catalog.collectionForProgress(baseID:legacy.id,cycle:1,calibrated:true,
            issued:{ !(solved[$0] ?? []).isEmpty }),fresh)
    }

    func testHistoryKeepsVersionedRootAndActualContiguousCompletion() {
        var history = ExpeditionCosmosHistory(calibrated:true)
        XCTAssertEqual(history.current,.calibratedCuratedV4)
        let date = Date(timeIntervalSince1970:1798416000)
        let all: (String) -> Set<Int> = { _ in Set(0..<5000) }
        let first = history.advanceJourneyIfEligible(now:date,solved:all)
        XCTAssertEqual(first,.journeyV4(started:1798416000,galaxy:0))
        let second = history.advanceJourneyIfEligible(now:date,solved:all)
        XCTAssertEqual(second,.journeyV4(started:1798416000,galaxy:1))
        XCTAssertEqual(history.initial,.calibratedCuratedV4)
    }
}
