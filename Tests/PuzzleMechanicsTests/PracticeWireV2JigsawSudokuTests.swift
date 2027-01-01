import Foundation
import XCTest
@testable import PuzzleMechanics

final class PracticeWireV2JigsawSudokuTests: XCTestCase {
    private typealias Wire = PracticeWireV2
    private func request(_ band: Difficulty, _ seed: UInt64, _ operation: Wire.Operation = .generate,
                         entries: [Int?]? = nil) -> Wire.Request {
        .init(family: .jigsawSudoku, operation: operation, recipeVersion: 2, difficulty: band,
              seed: String(seed), entries: entries)
    }
    private func response(_ request: Wire.Request) throws -> Wire.Response {
        let raw = Wire.handle(try JSONEncoder().encode(request))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: raw) as? [String: Any])
        if let numeric = json["numeric"] as? [String: Any] {
            XCTAssertEqual(Set(json.keys), ["schemaVersion","family","recipeVersion","difficulty","seed","numeric"])
            XCTAssertEqual(Set(numeric.keys), ["size","symbols","givens","regions","conflicts","solved"])
        }
        return try JSONDecoder().decode(Wire.Response.self, from: raw)
    }

    func testCalibratedIrregularRegionsAndRealRules() throws {
        XCTAssertEqual(Wire.Family.jigsawSudoku.supportedDifficulties, [.beginner, .easy, .medium, .hard])
        var regionWitnesses = 0
        for band in [Difficulty.beginner, .easy] {
            let roots: [UInt64] = band == .beginner ? [1, 3] : [1, 3, 9, 37]
            let sizes = band == .beginner ? [6, 6] : [6, 6, 7, 8]
            let seeds: [UInt64] = band == .beginner ? [1, 3] : [1, 5875619267695600149, 9, 37]
            for (index, root) in roots.enumerated() {
                let generated = try response(request(band, root))
                let board = try XCTUnwrap(generated.numeric)
                let seed = try XCTUnwrap(generated.seed.flatMap(UInt64.init))
                let puzzle = try XCTUnwrap(CalibratedPuzzleGenerator.replay(kind: .jigsawSudoku, difficulty: band, seed: seed))
                let layout = try XCTUnwrap(board.regions), n = board.size
                print("Jigsaw Sudoku V2 witness \(band) root \(root) seed \(seed) size \(n)")
                XCTAssertEqual(n, sizes[index]); XCTAssertEqual(seed, seeds[index])
                XCTAssertEqual(n, puzzle.size)
                XCTAssertEqual(layout, puzzle.layout)
                XCTAssertTrue(Regions.isJigsaw(n: n, layout: layout))
                XCTAssertEqual(board.symbols, Array(1...n))
                XCTAssertEqual(board.givens, puzzle.givens)
                XCTAssertNil(board.target); XCTAssertNil(board.dotLayout)
                XCTAssertNil(board.rowClues); XCTAssertNil(board.columnClues); XCTAssertNil(board.inequalities)
                XCTAssertFalse(board.solved); XCTAssertTrue(board.conflicts.isEmpty)
                XCTAssertEqual(generated, try response(request(band, seed, .evaluate, entries: puzzle.startEntries)))
                if seed != root {
                    XCTAssertEqual(Wire.execute(request(band, root, .evaluate, entries: puzzle.startEntries)).error,
                                   .unavailable)
                }
                let blank = try XCTUnwrap(puzzle.givens.firstIndex(where: { $0 == nil }))
                let group = layout.indices.filter { layout[$0] == layout[blank] }
                // Edit two distinct cells in the same actual irregular region;
                // neither shares a row/column when that witness is available.
                var entries = puzzle.startEntries
                if let peer = group.first(where: { $0 != blank && $0/n != blank/n && $0%n != blank%n }) {
                    regionWitnesses += 1
                    let value = entries[peer] ?? 1
                    entries[peer] = value
                    entries[blank] = value
                    let edited = try XCTUnwrap(response(request(band, seed, .evaluate, entries: entries)).numeric)
                    XCTAssertEqual(edited.regions, layout)
                    XCTAssertEqual(edited.conflicts, Rules.conflicts(in: puzzle, entries: entries).sorted())
                    XCTAssertTrue(edited.conflicts.contains(blank)); XCTAssertTrue(edited.conflicts.contains(peer))
                    XCTAssertFalse(edited.solved)
                }
                entries = puzzle.startEntries; entries[blank] = n+1
                XCTAssertEqual(Wire.execute(request(band, seed, .evaluate, entries: entries)).error, .invalidInput)
                if let locked = puzzle.givens.firstIndex(where: { $0 != nil }) {
                    entries = puzzle.startEntries; entries[locked] = nil
                    XCTAssertEqual(Wire.execute(request(band, seed, .evaluate, entries: entries)).error, .invalidInput)
                }
                let solved = try XCTUnwrap(response(request(band, seed, .evaluate, entries: puzzle.solution.map(Optional.some))).numeric)
                XCTAssertTrue(solved.solved); XCTAssertTrue(solved.conflicts.isEmpty)
                XCTAssertEqual(solved.regions, layout)
            }
        }
        XCTAssertGreaterThan(regionWitnesses, 0, "must prove an irregular-region-only peer")
    }

    func testShapeAdmissionAndCallerGeometryFailClosed() throws {
        XCTAssertEqual(Wire.execute(request(.expert, 1)).error, .unsupportedDifficulty)
        XCTAssertEqual(Wire.execute(request(.beginner, 1, .evaluate, entries: Array(repeating: nil, count: 49))).error, .invalidInput)
        let raw = Data(#"{"schemaVersion":2,"family":"jigsawSudoku","operation":"generate","recipeVersion":2,"difficulty":"beginner","seed":"1","regions":[0]}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(Wire.Response.self, from: Wire.handle(raw)).error, .invalidRequest)
    }
}
