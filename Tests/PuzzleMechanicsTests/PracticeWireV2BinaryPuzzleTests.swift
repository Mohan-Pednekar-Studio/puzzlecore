import Foundation
import XCTest
@testable import PuzzleMechanics

final class PracticeWireV2BinaryPuzzleTests: XCTestCase {
    private typealias Wire = PracticeWireV2

    private func request(_ band: Difficulty, _ seed: UInt64, _ operation: Wire.Operation = .generate,
                         entries: [Int?]? = nil, inputs: [Int]? = nil) -> Wire.Request {
        .init(family: .binaryPuzzle, operation: operation, recipeVersion: 2, difficulty: band,
              seed: String(seed), entries: entries, inputs: inputs)
    }

    private func response(_ request: Wire.Request) throws -> Wire.Response {
        let raw = Wire.handle(try JSONEncoder().encode(request))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: raw) as? [String: Any])
        if let numeric = json["numeric"] as? [String: Any] {
            XCTAssertEqual(Set(json.keys), ["schemaVersion", "family", "recipeVersion", "difficulty", "seed", "numeric"])
            XCTAssertEqual(Set(numeric.keys), ["size", "symbols", "givens", "conflicts", "solved"])
        }
        return try JSONDecoder().decode(Wire.Response.self, from: raw)
    }

    func testActualCalibratedSizesAndBinaryInputSemantics() throws {
        XCTAssertEqual(Wire.Family.binaryPuzzle.supportedDifficulties, [.beginner, .medium, .hard, .expert])
        XCTAssertEqual(Wire.Family.binaryPuzzle.recipeVersion, CalibratedPuzzleGenerator.version)
        // These witnessed roots in the existing calibrated generator cover
        // all four board sizes, including an advanced Medium accepted seed.
        let witnesses: [(Difficulty, UInt64, Int)] = [
            (.beginner, 1, 6), (.beginner, 3, 8), (.medium, 1, 10), (.medium, 314, 12)
        ]
        for (band, root, size) in witnesses {
            let generated = try response(request(band, root))
            let visible = try XCTUnwrap(generated.numeric)
            let seed = try XCTUnwrap(generated.seed.flatMap(UInt64.init))
            let puzzle = try XCTUnwrap(CalibratedPuzzleGenerator.replay(kind: .takuzu, difficulty: band, seed: seed))
            XCTAssertEqual(generated.family, .binaryPuzzle)
            XCTAssertEqual(generated.difficulty, band)
            XCTAssertEqual(generated.recipeVersion, 2)
            XCTAssertEqual(visible.size, size)
            XCTAssertEqual(visible.givens, puzzle.givens)
            XCTAssertEqual(visible.symbols, [0, 1])
            XCTAssertNil(visible.target); XCTAssertNil(visible.regions)
            XCTAssertNil(generated.error); XCTAssertNil(generated.relay); XCTAssertNil(generated.mill)
            XCTAssertFalse(visible.solved); XCTAssertTrue(visible.conflicts.isEmpty)
            XCTAssertEqual(generated, try response(request(band, seed, .evaluate, entries: puzzle.startEntries)))
            if seed != root {
                XCTAssertEqual(Wire.execute(request(band, root, .evaluate, entries: puzzle.startEntries)).error, .unavailable)
            }

            let blank = try XCTUnwrap(puzzle.givens.firstIndex(where: { $0 == nil }))
            let lockedZero = try XCTUnwrap(puzzle.givens.firstIndex(of: 0))
            let lockedOne = try XCTUnwrap(puzzle.givens.firstIndex(of: 1))
            var entries = puzzle.startEntries
            for value in [0, 1] {
                entries[blank] = value
                let shown = try XCTUnwrap(response(request(band, seed, .evaluate, entries: entries)).numeric)
                XCTAssertEqual(shown.conflicts, Rules.conflicts(in: puzzle, entries: entries).sorted())
                XCTAssertFalse(shown.solved)
            }
            entries[blank] = nil
            XCTAssertEqual(generated, try response(request(band, seed, .evaluate, entries: entries)))
            entries[lockedZero] = nil
            XCTAssertEqual(Wire.execute(request(band, seed, .evaluate, entries: entries)).error, .invalidInput)
            entries[lockedZero] = 1
            XCTAssertEqual(Wire.execute(request(band, seed, .evaluate, entries: entries)).error, .invalidInput)
            entries[lockedZero] = 0; entries[lockedOne] = 0
            XCTAssertEqual(Wire.execute(request(band, seed, .evaluate, entries: entries)).error, .invalidInput)

            // A fully filled correct unique board with one mutable symbol
            // flipped necessarily violates its row and column counts.
            entries = puzzle.solution.map(Optional.some)
            entries[blank] = 1 - puzzle.solution[blank]
            let conflict = try XCTUnwrap(response(request(band, seed, .evaluate, entries: entries)).numeric)
            XCTAssertFalse(conflict.solved)
            XCTAssertTrue(conflict.conflicts.contains(blank))
            XCTAssertEqual(conflict.conflicts, Rules.conflicts(in: puzzle, entries: entries).sorted())
            entries[blank] = puzzle.solution[blank]
            let solved = try XCTUnwrap(response(request(band, seed, .evaluate, entries: entries)).numeric)
            XCTAssertTrue(solved.solved); XCTAssertTrue(solved.conflicts.isEmpty)
        }
    }

    func testInvalidShapesAndSymbolsFailClosed() throws {
        for band in [Difficulty.easy] {
            XCTAssertEqual(Wire.execute(request(band, 1)).error, .unsupportedDifficulty)
        }
        for (band, validCounts) in [(Difficulty.beginner, [36, 64]), (.medium, [100, 144])] {
            for count in [0, 16, 35, 36, 37, 49, 63, 64, 65, 81, 99, 100, 101, 143, 144, 145, 500]
                where !validCounts.contains(count) {
                XCTAssertEqual(Wire.execute(request(band, 1, .evaluate, entries: [Int?](repeating: nil, count: count))).error, .invalidInput)
            }
            for count in validCounts {
                for digit in [-1, 2, 100] {
                    var entries = [Int?](repeating: nil, count: count); entries[0] = digit
                    XCTAssertEqual(Wire.execute(request(band, 1, .evaluate, entries: entries)).error, .invalidInput)
                }
            }
        }
        XCTAssertEqual(Wire.execute(request(.beginner, 1, .evaluate, entries: [Int?](repeating: nil, count: 64))).error, .invalidInput)
        XCTAssertEqual(Wire.execute(request(.medium, 1, .evaluate, entries: [Int?](repeating: nil, count: 144))).error, .invalidInput)
        XCTAssertEqual(Wire.execute(request(.beginner, 1, .evaluate, inputs: [0])).error, .invalidInput)
        XCTAssertEqual(Wire.execute(request(.beginner, 1, .generate, entries: [])).error, .invalidInput)
        let answer = Data(#"{"schemaVersion":2,"family":"binaryPuzzle","operation":"generate","recipeVersion":2,"difficulty":"beginner","seed":"1","solution":[0]}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(Wire.Response.self, from: Wire.handle(answer)).error, .invalidRequest)
    }
}
