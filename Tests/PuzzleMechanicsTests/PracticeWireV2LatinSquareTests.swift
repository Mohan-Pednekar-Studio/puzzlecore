import Foundation
import XCTest
@testable import PuzzleMechanics

final class PracticeWireV2LatinSquareTests: XCTestCase {
    private typealias Wire = PracticeWireV2

    private func request(_ band: Difficulty, _ seed: UInt64, _ operation: Wire.Operation = .generate,
                         entries: [Int?]? = nil, inputs: [Int]? = nil) -> Wire.Request {
        .init(family: .latinSquare, operation: operation, recipeVersion: 2, difficulty: band,
              seed: String(seed), entries: entries, inputs: inputs)
    }

    private func response(_ request: Wire.Request) throws -> Wire.Response {
        let raw = Wire.handle(try JSONEncoder().encode(request))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: raw) as? [String: Any])
        if let numeric = json["numeric"] as? [String: Any] {
            XCTAssertEqual(Set(json.keys), ["schemaVersion", "family", "recipeVersion", "difficulty", "seed", "numeric"])
            XCTAssertEqual(Set(numeric.keys), ["size", "symbols", "givens", "conflicts", "solved"],
                           "No solution, target, region or product metadata is exported")
        }
        return try JSONDecoder().decode(Wire.Response.self, from: raw)
    }

    func testExistingCalibratedLatinSquareBandsAndActualRules() throws {
        XCTAssertEqual(Wire.Family.latinSquare.supportedDifficulties, [.beginner, .easy])
        XCTAssertEqual(Wire.Family.latinSquare.recipeVersion, CalibratedPuzzleGenerator.version)
        for band in Wire.Family.latinSquare.supportedDifficulties {
            for root in [UInt64(1), 42, 314] {
                let generated = try response(request(band, root))
                let visible = try XCTUnwrap(generated.numeric)
                let seed = try XCTUnwrap(generated.seed.flatMap(UInt64.init))
                let puzzle = try XCTUnwrap(CalibratedPuzzleGenerator.replay(kind: .latinSquare, difficulty: band, seed: seed))
                XCTAssertEqual(generated.family, .latinSquare)
                XCTAssertEqual(generated.recipeVersion, 2)
                XCTAssertEqual(generated.difficulty, band)
                XCTAssertNil(generated.relay); XCTAssertNil(generated.mill); XCTAssertNil(generated.error)
                XCTAssertTrue((5...8).contains(visible.size))
                XCTAssertEqual(visible.size, puzzle.size)
                XCTAssertEqual(visible.symbols, Array(1...puzzle.size))
                XCTAssertEqual(visible.givens, puzzle.givens)
                XCTAssertNil(visible.regions); XCTAssertNil(visible.target)
                XCTAssertFalse(visible.solved); XCTAssertTrue(visible.conflicts.isEmpty)
                XCTAssertEqual(generated, try response(request(band, seed, .evaluate, entries: puzzle.startEntries)))
                if seed != root {
                    XCTAssertEqual(Wire.execute(request(band, root, .evaluate, entries: puzzle.startEntries)).error,
                                   .unavailable)
                }
                if root == 1 {
                    let n = puzzle.size
                    let rows = (0..<n).map { Array(($0*n)..<(($0+1)*n)) }
                    let cols = (0..<n).map { col in (0..<n).map { $0*n+col } }
                    for groups in [rows, cols] {
                        var witness: (Int, Int)?
                        for group in groups {
                            if let blank = group.first(where: { puzzle.givens[$0] == nil }),
                               let clue = group.first(where: { puzzle.givens[$0] != nil }) {
                                witness = (blank, clue); break
                            }
                        }
                        let (blank, clue) = try XCTUnwrap(witness)
                        var entries = puzzle.startEntries
                        entries[blank] = try XCTUnwrap(entries[clue])
                        let conflict = try XCTUnwrap(response(request(band, seed, .evaluate, entries: entries)).numeric)
                        XCTAssertFalse(conflict.solved)
                        XCTAssertEqual(conflict.conflicts, Rules.conflicts(in: puzzle, entries: entries).sorted())
                        XCTAssertTrue(conflict.conflicts.contains(blank)); XCTAssertTrue(conflict.conflicts.contains(clue))
                        entries[clue] = nil
                        XCTAssertEqual(Wire.execute(request(band, seed, .evaluate, entries: entries)).error, .invalidInput)
                    }
                    let solved = try XCTUnwrap(response(request(band, seed, .evaluate,
                                                              entries: puzzle.solution.map(Optional.some))).numeric)
                    XCTAssertTrue(solved.solved); XCTAssertTrue(solved.conflicts.isEmpty)
                }
            }
        }
    }

    func testLatinSquareShapeAndAdmissionFailClosedBeforeReplay() throws {
        for band in [Difficulty.medium, .hard, .expert] {
            XCTAssertEqual(Wire.execute(request(band, 1)).error, .unsupportedDifficulty)
        }
        for count in [0, 16, 24, 26, 35, 48, 63, 65, 81, 101] {
            let entries = [Int?](repeating: nil, count: count)
            XCTAssertEqual(Wire.execute(request(.beginner, 1, .evaluate, entries: entries)).error, .invalidInput)
        }
        for size in 5...8 {
            for digit in [-1, 0, size + 1, 100] {
                var entries = [Int?](repeating: nil, count: size * size); entries[0] = digit
                XCTAssertEqual(Wire.execute(request(.beginner, 1, .evaluate, entries: entries)).error, .invalidInput)
            }
        }
        XCTAssertEqual(Wire.execute(request(.beginner, 1, .evaluate, inputs: [0])).error, .invalidInput)
        XCTAssertEqual(Wire.execute(request(.beginner, 1, .generate, entries: [])).error, .invalidInput)
        let answerField = Data(#"{"schemaVersion":2,"family":"latinSquare","operation":"generate","recipeVersion":2,"difficulty":"beginner","seed":"1","solution":[1]}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(Wire.Response.self, from: Wire.handle(answerField)).error, .invalidRequest)
    }
}
