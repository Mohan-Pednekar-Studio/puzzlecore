@testable import PuzzleMechanics
import XCTest
@testable import PuzzleCore

final class OdysseyDiscoveryTests: XCTestCase {
    private typealias D = OdysseyDiscovery

    private func allCleared(_ kinds: Set<PuzzleKind>) -> [PuzzleKind: Set<Difficulty>] {
        Dictionary(uniqueKeysWithValues: kinds.map {
            ($0, Set(CalibratedPuzzleGenerator.availableDifficulties(for: $0)))
        })
    }

    func testEveryReleasedFamilyIsAStarterOrOneDestination() {
        XCTAssertEqual(D.catalogue.count, Set(D.catalogue).count, "no family appears twice")
        XCTAssertEqual(Set(D.catalogue), Set(PuzzleKind.releasedKindsV1),
                       "a new released family needs a destination")
        XCTAssertTrue((5...6).contains(D.starters.count))
        XCTAssertFalse(D.isCatalogued(.slidingTiles), "internal experiments stay outside discovery")
        for kind in D.starters {
            XCTAssertTrue(CalibratedPuzzleGenerator.supports(.beginner, for: kind), "\(kind) starts at Lunar")
        }
    }

    func testRoutesComeFromStartersOrNearerDestinations() {
        var earlier = Set(D.starters)
        for destination in D.destinations {
            XCTAssertFalse(destination.routes.isEmpty)
            for route in destination.routes {
                XCTAssertTrue(earlier.contains(route), "\(destination.kind) is led to by a later \(route)")
            }
            earlier.insert(destination.kind)
        }
    }

    func testEveryDestinationIsReachableByPlaying() {
        var discovered = Set(D.starters)
        while discovered.count < D.catalogue.count {
            let cleared = allCleared(discovered)
            let next = D.destinations.filter { D.state(of: $0, discovered: discovered, cleared: cleared) == .charted }
            XCTAssertFalse(next.isEmpty, "stuck with \(discovered.count) families")
            if next.isEmpty { return }
            // One at a time, so no order of discovery is assumed.
            discovered.insert(next[next.count - 1].kind)
        }
    }

    func testNothingIsChartedBeforeAnyMastery() {
        let discovered = Set(D.starters)
        for destination in D.destinations {
            let state = D.state(of: destination, discovered: discovered, cleared: [:])
            XCTAssertTrue(state == .locked || state == .hidden, "\(destination.kind): \(state)")
        }
        let three: [PuzzleKind: Set<Difficulty>] = [.sudoku: [.beginner], .maze: [.beginner], .queens: [.beginner]]
        let nonogramDoor = D.destination(for: .takuzu)!
        XCTAssertEqual(D.state(of: nonogramDoor, discovered: discovered, cleared: three), .charted)
    }

    func testGuidanceUsesRealReachableChoicesAndRemainingMastery() {
        let discovered = Set(D.starters)
        let fresh = D.guidance(discovered: discovered, cleared: [:])
        XCTAssertTrue(fresh.ready.isEmpty)
        XCTAssertEqual(fresh.discoveredCount, 6)
        XCTAssertEqual(fresh.nextRing, .nearOrbit)
        XCTAssertEqual(fresh.missingMarks, 3)
        XCTAssertEqual(fresh.missingDepth, 0)
        XCTAssertEqual(fresh.nextLocked.map(\.kind), [.takuzu, .futoshiki, .pegSolitaire, .mapColouring])
        let clears: [PuzzleKind: Set<Difficulty>] = [.sudoku: [.beginner], .maze: [.beginner], .queens: [.beginner]]
        let unlocked = D.guidance(discovered: discovered, cleared: clears)
        XCTAssertEqual(unlocked.ready.map(\.kind), fresh.nextLocked.map(\.kind))
        XCTAssertEqual(unlocked.nextRing, .homeSystem)
        XCTAssertEqual(unlocked.missingMarks, 6)
        XCTAssertFalse(unlocked.complete)
        let branched = D.guidance(discovered: discovered.union([.mapColouring]), cleared: clears)
        XCTAssertFalse(branched.ready.contains { $0.kind == .mapColouring })
        XCTAssertEqual(branched.discoveredCount, 7)
    }

    func testGuidanceExplainsDepthGateWithoutInventingATimeOrPurchaseGate() {
        let discovered = Set(D.starters + D.destinations.filter { $0.ring <= .homeSystem }.map(\.kind))
        let clears = allCleared(discovered).mapValues { $0.filter { $0 <= .easy } }
        let guide = D.guidance(discovered: discovered, cleared: clears)
        XCTAssertTrue(guide.ready.isEmpty)
        XCTAssertEqual(guide.nextRing, .neighbouringStars)
        XCTAssertEqual(guide.missingDepth, 2)
        XCTAssertEqual(guide.missingMarks, max(0, 18 - guide.marks))
        let complete = D.guidance(discovered: Set(D.catalogue), cleared: allCleared(Set(D.catalogue)))
        XCTAssertTrue(complete.complete)
        XCTAssertTrue(complete.ready.isEmpty)
        XCTAssertNil(complete.nextRing)
        XCTAssertEqual(complete.hiddenCount, 0)
    }

    func testClearsOfUndiscoveredFamiliesEarnNoMarks() {
        let cleared: [PuzzleKind: Set<Difficulty>] = [.sudoku: [.beginner], .cageMath: [.beginner, .easy, .medium]]
        XCTAssertEqual(D.marks(discovered: Set(D.starters), cleared: cleared), 1)
        XCTAssertEqual(D.families(clearedAtLeast: .medium, discovered: Set(D.starters), cleared: cleared), 0)
    }

    func testBandsOutsideTheCatalogueEarnNoMarks() {
        XCTAssertEqual(D.marks(discovered: [.latinSquare], cleared: [.latinSquare: Set(Difficulty.allCases)]),
                       CalibratedPuzzleGenerator.availableDifficulties(for: .latinSquare).count)
    }

    /// The graph is permanent: a new family is appended, and nothing here is ever edited.
    func testTheGraphAndItsGatesAreFrozen() {
        XCTAssertEqual(D.Ring.allCases.map(\.requiredMarks), [3, 9, 18, 28, 40])
        XCTAssertEqual(D.destinations.prefix(17).map { "\($0.kind.rawValue) \($0.ring.rawValue) \($0.band.rawValue)" }, [
            "takuzu 0 beginner", "futoshiki 0 beginner", "pegSolitaire 0 beginner", "mapColouring 0 beginner",
            "magicSquare 1 beginner", "lightUp 1 easy", "knightsTour 1 beginner", "sowing 1 beginner",
            "waterJugs 1 beginner", "jigsawSudoku 2 beginner", "sumCages 2 beginner", "shapeFit 2 easy",
            "storehouseSowing 2 beginner", "skyscrapers 3 beginner", "loneNumbers 3 easy", "kropki 3 beginner",
            "cageMath 4 beginner",
        ])
    }

    func testEveryDiscoveryPuzzleIsAtTheFamilysLowestBand() {
        for destination in D.destinations {
            XCTAssertEqual(destination.band,
                           CalibratedPuzzleGenerator.availableDifficulties(for: destination.kind).first,
                           "\(destination.kind): a new lowest band needs a new recipe, not an edit")
        }
    }

    func testOldClearsAtUnofferedBandsDoNotOpenTheDepthGate() {
        let cleared: [PuzzleKind: Set<Difficulty>] = [.sudoku: [.hard], .queens: [.expert]]
        XCTAssertEqual(D.families(clearedAtLeast: .hard, discovered: Set(D.starters), cleared: cleared), 0)
    }

    func testDiscoveryPuzzlesAreFreshSeededPuzzlesAtTheLowestBand() throws {
        var seeds: Set<UInt64> = []
        for destination in D.destinations {
            for calibrated in [false, true] {
                let ref = D.ref(for: destination.kind, calibrated: calibrated)
                let level = try XCTUnwrap(Expedition.level(ref))
                XCTAssertEqual(level.kind, destination.kind)
                XCTAssertEqual(level.difficulty, destination.band)
                XCTAssertEqual(level.usesCalibratedRecipe, calibrated)
                XCTAssertTrue(Expedition.isExpedition(ref.packID))
                XCTAssertNil(ExpeditionCosmos.ID.parse(packID: ref.packID), "not a map site")
                XCTAssertNil(PackCatalog.bundled.level(ref))
                seeds.insert(level.seed)
            }
        }
        XCTAssertEqual(seeds.count, D.destinations.count * 2)
    }

    func testEveryDiscoveryPuzzleGenerates() throws {
        for destination in D.destinations {
            for calibrated in [false, true] {
                let level = try XCTUnwrap(Expedition.level(D.ref(for: destination.kind, calibrated: calibrated)))
                let puzzle = try XCTUnwrap(level.resolvedPuzzle(), "\(destination.kind) calibrated \(calibrated)")
                XCTAssertEqual(puzzle.kind, destination.kind)
                XCTAssertEqual(puzzle.difficulty, destination.band)
                XCTAssertTrue(PuzzleValidator.validate(puzzle).isValid, "\(destination.kind)")
                XCTAssertEqual(level.resolvedPuzzle(), puzzle, "the same board every time")
            }
        }
    }

    func testMalformedDiscoveryIDsAreRejected() {
        for id in ["expedition.discovery.v1.sudoku", "expedition.discovery.v2.takuzu",
                   "expedition.discovery.v1.takuzu.1", "expedition.discovery.takuzu",
                   "expedition.discovery.v1.slidingTiles"] {
            XCTAssertNil(D.parse(packID: id), id)
            XCTAssertNil(Expedition.pack(id: id), id)
        }
    }

    func testChartPositionsAreSeparate() {
        let points = D.catalogue.map { (kind: $0, point: D.chartPosition(of: $0)) }
        for (i, a) in points.enumerated() {
            XCTAssertLessThanOrEqual(max(abs(a.point.x), abs(a.point.y)), 1.0001)
            for b in points[(i + 1)...] {
                XCTAssertGreaterThan(hypot(a.point.x - b.point.x, a.point.y - b.point.y), 0.12,
                                     "\(a.kind) and \(b.kind) overlap")
            }
        }
    }
}
