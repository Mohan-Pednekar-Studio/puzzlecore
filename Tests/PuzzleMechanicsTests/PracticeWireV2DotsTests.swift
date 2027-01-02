import Foundation
import XCTest
@testable import PuzzleMechanics

final class PracticeWireV2DotsTests: XCTestCase {
    private typealias Wire = PracticeWireV2
    private func request(_ band: Difficulty, _ seed: UInt64, _ operation: Wire.Operation = .generate,
                         entries: [Int?]? = nil) -> Wire.Request {
        .init(family: .dots, operation: operation, recipeVersion: 2, difficulty: band,
              seed: String(seed), entries: entries)
    }
    private func response(_ request: Wire.Request) throws -> Wire.Response {
        let raw = Wire.handle(try JSONEncoder().encode(request))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: raw) as? [String: Any])
        if let numeric = json["numeric"] as? [String: Any] {
            XCTAssertEqual(Set(json.keys), ["schemaVersion", "family", "recipeVersion", "difficulty", "seed", "numeric"])
            XCTAssertEqual(Set(numeric.keys), ["size","symbols","givens","dotLayout","conflicts","solved"])
        }
        return try JSONDecoder().decode(Wire.Response.self, from: raw)
    }

    func testExistingDotsRoutesPreservePublicGeometryAndEvaluateRealRules() throws {
        XCTAssertEqual(Wire.Family.dots.supportedDifficulties, [.beginner, .easy, .medium])
        var kinds = Set<Int>()
        for band in [Difficulty.beginner, .easy] {
            let roots: [UInt64] = band == .beginner ? [1,3,23] : [1,10,23,66]
            let expectedSizes = band == .beginner ? [4,5,4] : [6,7,5,4]
            let expectedSeeds: [UInt64] = band == .beginner ? [1,3,13493201453067590443] : [1,10,23,66]
            for (index, root) in roots.enumerated() {
                let generated = try response(request(band, root))
                let numeric = try XCTUnwrap(generated.numeric)
                let seed = try XCTUnwrap(generated.seed.flatMap(UInt64.init))
                let p = try XCTUnwrap(CalibratedPuzzleGenerator.replay(kind: .kropki, difficulty: band, seed: seed))
                let layout = try XCTUnwrap(numeric.dotLayout)
                let n = p.size
                print("Dots V2 witness \(band) root \(root) accepted \(seed) size \(n)")
                XCTAssertEqual(n, expectedSizes[index])
                XCTAssertEqual(seed, expectedSeeds[index])
                XCTAssertEqual(layout, p.layout)
                XCTAssertEqual(layout.count, n*n)
                XCTAssertEqual(numeric.givens, p.givens)
                XCTAssertEqual(numeric.symbols, Array(1...n))
                XCTAssertNil(numeric.target); XCTAssertNil(numeric.regions)
                XCTAssertNil(numeric.rowClues); XCTAssertNil(numeric.columnClues); XCTAssertNil(numeric.inequalities)
                for (i, code) in layout.enumerated() {
                    XCTAssertTrue((0...8).contains(code))
                    if i % n == n-1 { XCTAssertEqual(code % 3, 0) }
                    if i / n == n-1 { XCTAssertEqual(code / 3, 0) }
                    if i % n < n-1 { kinds.insert(code % 3) }
                    if i / n < n-1 { kinds.insert(code / 3) }
                }
                XCTAssertFalse(numeric.solved); XCTAssertTrue(numeric.conflicts.isEmpty)
                XCTAssertEqual(generated, try response(request(band, seed, .evaluate, entries: p.startEntries)))
                var entries = p.startEntries
                let blank = try XCTUnwrap(entries.firstIndex(where: { $0 == nil }))
                entries[blank] = n
                let edited = try XCTUnwrap(response(request(band, seed, .evaluate, entries: entries)).numeric)
                XCTAssertEqual(edited.conflicts, Rules.conflicts(in: p, entries: entries).sorted())
                XCTAssertEqual(edited.dotLayout, layout)
                entries[blank] = nil
                XCTAssertEqual(generated, try response(request(band, seed, .evaluate, entries: entries)))
                entries[blank] = n+1
                XCTAssertEqual(Wire.execute(request(band, seed, .evaluate, entries: entries)).error, .invalidInput)
                if let locked = p.givens.firstIndex(where: { $0 != nil }) {
                    entries = p.startEntries; entries[locked] = nil
                    XCTAssertEqual(Wire.execute(request(band, seed, .evaluate, entries: entries)).error, .invalidInput)
                }
                let solved = try XCTUnwrap(response(request(band, seed, .evaluate, entries: p.solution.map(Optional.some))).numeric)
                XCTAssertTrue(solved.solved); XCTAssertTrue(solved.conflicts.isEmpty); XCTAssertEqual(solved.dotLayout, layout)
            }
        }
        XCTAssertEqual(kinds, [0,1,2], "witnesses include real absent, consecutive and double edges")
    }

    func testRequestCannotSupplyGeometryOrCrossRouteInputs() throws {
        XCTAssertEqual(Wire.execute(request(.hard, 1)).error, .unsupportedDifficulty)
        XCTAssertEqual(Wire.execute(request(.beginner, 1, .evaluate, entries: Array(repeating: nil, count: 36))).error, .invalidInput)
        let raw = Data(#"{"schemaVersion":2,"family":"dots","operation":"generate","recipeVersion":2,"difficulty":"beginner","seed":"1","dotLayout":[0]}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(Wire.Response.self, from: Wire.handle(raw)).error, .invalidRequest)
        let other = Wire.Request(family: .magicSquare, operation: .generate, recipeVersion: 2, difficulty: .beginner, seed: "1")
        XCTAssertNil(try JSONDecoder().decode(Wire.Response.self, from: Wire.handle(JSONEncoder().encode(other))).numeric?.dotLayout)
    }
}
