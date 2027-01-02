import Foundation
import XCTest
import PuzzleMechanics

final class PracticeCapabilitiesTests: XCTestCase {
    func testEveryEngineFamilyAndCurrentWireRouteIsMappedExactlyOnce() throws {
        let snapshot = PracticeCapabilities.snapshot()
        XCTAssertEqual(snapshot.schemaVersion, 1)
        XCTAssertEqual(snapshot.families.map(\.id), snapshot.families.map(\.id).sorted())
        XCTAssertEqual(Set(snapshot.families.map(\.id)).count, snapshot.families.count)
        let byID = Dictionary(uniqueKeysWithValues: snapshot.families.map { ($0.id, $0) })
        for kind in PuzzleKind.allCases {
            let family = try XCTUnwrap(byID[kind.rawValue])
            XCTAssertEqual(family.recipeVersion, CalibratedPuzzleGenerator.version)
            XCTAssertEqual(family.qualifiedBands, CalibratedPuzzleGenerator.availableDifficulties(for: kind))
        }
        let routes = snapshot.families.flatMap(\.routes)
        XCTAssertEqual(routes.count, PracticeWire.Family.allCases.count + PracticeWireV2.Family.allCases.count)
        for family in PracticeWire.Family.allCases {
            let matches = routes.filter { $0.schemaVersion == PracticeWire.schemaVersion && $0.family == family.rawValue }
            XCTAssertEqual(matches.count, 1)
            XCTAssertEqual(matches.first?.recipeVersion, PracticeWire.recipeVersion)
            XCTAssertEqual(matches.first?.bands, PracticeWire.supportedDifficulties.sorted())
        }
        for family in PracticeWireV2.Family.allCases {
            let matches = routes.filter { $0.schemaVersion == PracticeWireV2.schemaVersion && $0.family == family.rawValue }
            XCTAssertEqual(matches.count, 1)
            XCTAssertEqual(matches.first?.recipeVersion, family.recipeVersion)
            XCTAssertEqual(matches.first?.bands, family.supportedDifficulties.sorted())
        }
        for family in snapshot.families {
            XCTAssertEqual(family.qualifiedBands, Array(Set(family.qualifiedBands)).sorted())
            for route in family.routes {
                XCTAssertTrue(Set(route.bands).isSubset(of: Set(family.qualifiedBands)), family.id)
            }
        }
        XCTAssertEqual(byID["takuzu"]?.routes.first?.family, "binaryPuzzle")
        XCTAssertEqual(byID["kropki"]?.routes.first?.family, "dots")
        XCTAssertNil(byID["binaryPuzzle"])
        XCTAssertNil(byID["dots"])
        XCTAssertEqual(byID["pandiagonal"]?.qualifiedBands, PandiagonalPracticeGenerator.supportedDifficulties)
        XCTAssertEqual(byID["pandiagonal"]?.routes.first?.bands, [.beginner, .easy])
        XCTAssertEqual(byID["huntGraph"]?.routes.first?.input, .moves)
        XCTAssertEqual(byID["loopTree"]?.routes.first?.input, .links)
        XCTAssertEqual(byID["tigerTrap"]?.routes.first?.input, .moves)
        XCTAssertEqual(byID["ringMaze"]?.routes.first?.input, .inputs)
        XCTAssertEqual(byID["numberPyramid"]?.routes.first?.input, .entries)
        XCTAssertEqual(byID["nonogram"]?.routes.first?.bands, CalibratedPuzzleGenerator.availableDifficulties(for: .nonogram))
        for id in ["queens","lightUp","loneNumbers"] { XCTAssertEqual(byID[id]?.routes.first?.input, .entries) }
        XCTAssertEqual(byID["mineLogic"]?.qualifiedBands,[.beginner,.easy])
        XCTAssertEqual(byID["mineLogic"]?.renderer,.markGrid)
        XCTAssertEqual(byID["mineLogic"]?.routes.first?.input,.entries)
    }

    func testEveryQualifiedNeutralBandHasAnInputOnlyTransport() {
        // All classic and regional families in the shared engine must have
        // an input-only route for every actually proof-qualified band. Product
        // renderers remain a separate, stricter per-platform release gate.
        for family in PracticeCapabilities.snapshot().families {
            XCTAssertEqual(Set(family.routes.flatMap(\.bands)),Set(family.qualifiedBands),
                           "Missing shared transport for \(family.id)")
        }
    }

    func testMetadataIsDeterministicAndDoesNotExposePrivateBoardData() throws {
        let encoded = try PracticeCapabilities.encodedJSON()
        XCTAssertEqual(encoded, try PracticeCapabilities.encodedJSON())
        XCTAssertEqual(try JSONDecoder().decode(PracticeCapabilities.Snapshot.self, from: encoded), PracticeCapabilities.snapshot())
        let data = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        XCTAssertEqual(Set(data.keys), ["schemaVersion", "families"])
        let families = try XCTUnwrap(data["families"] as? [[String: Any]])
        for item in families {
            XCTAssertEqual(Set(item.keys), ["id", "recipeVersion", "qualifiedBands", "renderer", "routes"])
            for route in try XCTUnwrap(item["routes"] as? [[String: Any]]) {
                XCTAssertEqual(Set(route.keys), ["schemaVersion", "family", "recipeVersion", "bands", "input"])
            }
        }
    }

    func testV1RejectsOtherBandsBeforeSeedEvaluation() {
        for family in PracticeWire.Family.allCases {
            for band in Difficulty.allCases where !PracticeWire.supportedDifficulties.contains(band) {
                let reply = PracticeWire.execute(.init(family: family, operation: .generate, difficulty: band, seed: "invalid"))
                XCTAssertEqual(reply.error, .unsupportedDifficulty)
            }
        }
    }
}
