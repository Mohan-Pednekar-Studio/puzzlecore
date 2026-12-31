import Foundation
import XCTest
@testable import PuzzleMechanics

final class PracticeWireV2SudokuTests: XCTestCase {
    private typealias Wire = PracticeWireV2
    private func request(_ band: Difficulty, _ seed: UInt64, _ operation: Wire.Operation = .generate,
                         entries: [Int?]? = nil, inputs: [Int]? = nil) -> Wire.Request {
        .init(family: .sudoku, operation: operation, recipeVersion: 2, difficulty: band,
              seed: String(seed), entries: entries, inputs: inputs)
    }

    private func response(_ request: Wire.Request) throws -> Wire.Response {
        let raw = Wire.handle(try JSONEncoder().encode(request))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: raw) as? [String: Any])
        func checkKeys(_ value: Any) {
            if let dictionary = value as? [String: Any] {
                XCTAssertFalse(dictionary.keys.contains {
                    ["solution","answer","account","provider","reward"].contains($0.lowercased())
                })
                dictionary.values.forEach(checkKeys)
            } else if let array = value as? [Any] { array.forEach(checkKeys) }
        }
        checkKeys(json)
        if let numeric = json["numeric"] as? [String: Any] {
            XCTAssertEqual(Set(numeric.keys), Set(["size","symbols","givens","regions","conflicts","solved"]))
        }
        return try JSONDecoder().decode(Wire.Response.self, from: raw)
    }

    func testExistingCalibratedSudokuBandsAndExactEngineGeometry() throws {
        XCTAssertEqual(Wire.Family.sudoku.supportedDifficulties, [.beginner, .easy, .medium])
        XCTAssertEqual(Wire.Family.sudoku.recipeVersion, CalibratedPuzzleGenerator.version)
        let regions = (0..<81).map { Sudoku.box($0 / 9, $0 % 9) }
        XCTAssertEqual(Set(regions), Set(0..<9))
        XCTAssertTrue((0..<9).allSatisfy { id in regions.filter { $0 == id }.count == 9 })
        for band in Wire.Family.sudoku.supportedDifficulties {
            // Multiple independent anchors keep on-demand calibration honest.
            for root in [UInt64(1), 42, 314] {
                let generated = try response(request(band, root))
                let visible = try XCTUnwrap(generated.numeric)
                let seed = try XCTUnwrap(generated.seed.flatMap(UInt64.init))
                XCTAssertEqual(generated.family, .sudoku)
                XCTAssertEqual(generated.recipeVersion, 2)
                XCTAssertEqual(generated.difficulty, band)
                XCTAssertNil(generated.relay); XCTAssertNil(generated.mill); XCTAssertNil(generated.error)
                XCTAssertEqual(visible.size, 9)
                XCTAssertEqual(visible.symbols, Array(1...9))
                XCTAssertEqual(visible.regions, regions)
                XCTAssertNil(visible.target)
                XCTAssertFalse(visible.solved)
                XCTAssertTrue(visible.conflicts.isEmpty)
                let puzzle = try XCTUnwrap(CalibratedPuzzleGenerator.replay(kind: .sudoku, difficulty: band, seed: seed))
                XCTAssertEqual(visible.givens, puzzle.givens)
                XCTAssertEqual(generated, try response(request(band, seed, .evaluate, entries: puzzle.startEntries)))
                if seed != root {
                    // The root is not an accepted puzzle; evaluation must not
                    // advance it to another board behind the caller's back.
                    XCTAssertEqual(Wire.execute(request(band, root, .evaluate, entries: puzzle.startEntries)).error,
                                   .unavailable)
                }
                if root == 1 {
                    // Actual row, column and box conflicts from the existing
                    // rule groups; no consumer-provided completion or answer.
                    for unit in [Array(Sudoku.units[0..<9]), Array(Sudoku.units[9..<18]), Array(Sudoku.units[18..<27])] {
                        var witness: (Int, Int)?
                        for cells in unit {
                            if let blank = cells.first(where: { puzzle.givens[$0] == nil }),
                               let clue = cells.first(where: { puzzle.givens[$0] != nil }) {
                                witness = (blank, clue); break
                            }
                        }
                        let (blank, clue) = try XCTUnwrap(witness)
                        var entries = puzzle.startEntries
                        entries[blank] = try XCTUnwrap(entries[clue])
                        let conflict = try XCTUnwrap(response(request(band, seed, .evaluate, entries: entries)).numeric)
                        XCTAssertFalse(conflict.solved)
                        XCTAssertEqual(conflict.regions, regions)
                        XCTAssertEqual(conflict.conflicts, Rules.conflicts(in: puzzle, entries: entries).sorted())
                        XCTAssertTrue(conflict.conflicts.contains(blank)); XCTAssertTrue(conflict.conflicts.contains(clue))
                        entries[clue] = nil
                        XCTAssertEqual(Wire.execute(request(band, seed, .evaluate, entries: entries)).error, .invalidInput)
                    }
                    let solved = try XCTUnwrap(response(request(band, seed, .evaluate,
                                                              entries: puzzle.solution.map(Optional.some))).numeric)
                    XCTAssertTrue(solved.solved)
                    XCTAssertTrue(solved.conflicts.isEmpty)
                    XCTAssertEqual(solved.regions, regions)
                }
            }
        }
    }

    func testSudokuShapeAndAdmissionFailClosedBeforeReplay() throws {
        for band in [Difficulty.hard, .expert] {
            XCTAssertEqual(Wire.execute(request(band, 1)).error, .unsupportedDifficulty)
        }
        for count in [0, 16, 80, 82, 100, 101] {
            let entries = [Int?](repeating: nil, count: count)
            XCTAssertEqual(Wire.execute(request(.beginner, 1, .evaluate, entries: entries)).error, .invalidInput)
        }
        for digit in [-1, 0, 10, 100] {
            var entries = [Int?](repeating: nil, count: 81); entries[0] = digit
            XCTAssertEqual(Wire.execute(request(.beginner, 1, .evaluate, entries: entries)).error, .invalidInput)
        }
        XCTAssertEqual(Wire.execute(request(.beginner, 1, .evaluate, inputs: [0])).error, .invalidInput)
        XCTAssertEqual(Wire.execute(request(.beginner, 1, .generate, entries: [])).error, .invalidInput)
        let answerField = Data(#"{"schemaVersion":2,"family":"sudoku","operation":"generate","recipeVersion":2,"difficulty":"beginner","seed":"1","solution":[1]}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(Wire.Response.self, from: Wire.handle(answerField)).error, .invalidRequest)
    }
}
