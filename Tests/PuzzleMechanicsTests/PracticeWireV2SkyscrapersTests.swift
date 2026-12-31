import Foundation
import XCTest
@testable import PuzzleMechanics

final class PracticeWireV2SkyscrapersTests: XCTestCase {
    private typealias Wire = PracticeWireV2
    private func request(_ band: Difficulty, _ seed: UInt64, _ operation: Wire.Operation = .generate,
                         entries: [Int?]? = nil, inputs: [Int]? = nil) -> Wire.Request {
        .init(family: .skyscrapers, operation: operation, recipeVersion: 2, difficulty: band,
              seed: String(seed), entries: entries, inputs: inputs)
    }

    private func response(_ request: Wire.Request) throws -> Wire.Response {
        let raw = Wire.handle(try JSONEncoder().encode(request))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: raw) as? [String: Any])
        if let numeric = json["numeric"] as? [String: Any] {
            XCTAssertEqual(Set(json.keys), ["schemaVersion", "family", "recipeVersion", "difficulty", "seed", "numeric"])
            XCTAssertEqual(Set(numeric.keys), ["size", "symbols", "givens", "rowClues", "columnClues", "conflicts", "solved"])
        }
        return try JSONDecoder().decode(Wire.Response.self, from: raw)
    }

    func testCalibratedRealCluesAndExactReplayInBothBands() throws {
        XCTAssertEqual(Wire.Family.skyscrapers.supportedDifficulties, [.beginner, .easy])
        XCTAssertEqual(Wire.Family.skyscrapers.recipeVersion, CalibratedPuzzleGenerator.version)
        for band in [Difficulty.beginner, .easy] {
            var witness: Wire.Response?
            for root in UInt64(1)...8 {
                let candidate = try response(request(band, root))
                if candidate.numeric != nil { witness = candidate; break }
                XCTAssertEqual(candidate.error, .unavailable)
            }
            let generated = try XCTUnwrap(witness)
            let numeric = try XCTUnwrap(generated.numeric)
            let seed = try XCTUnwrap(generated.seed.flatMap(UInt64.init))
            let rows = try XCTUnwrap(numeric.rowClues)
            let columns = try XCTUnwrap(numeric.columnClues)
            let puzzle = try XCTUnwrap(CalibratedPuzzleGenerator.replay(kind: .skyscrapers, difficulty: band, seed: seed))
            let n = puzzle.size
            print("Skyscrapers V2 witness \(band) seed \(seed) size \(n)")
            XCTAssertTrue([4,6,7].contains(n))
            XCTAssertEqual(numeric.size, n)
            XCTAssertEqual(numeric.symbols, Array(1...n))
            XCTAssertEqual(numeric.givens, puzzle.givens)
            XCTAssertEqual(rows, puzzle.rowClues); XCTAssertEqual(columns, puzzle.columnClues)
            XCTAssertEqual(rows.count, n); XCTAssertEqual(columns.count, n)
            XCTAssertTrue((rows + columns).allSatisfy { $0.count == 2 && $0.allSatisfy { (0...n).contains($0) } })
            XCTAssertTrue((rows + columns).joined().contains(where: { $0 > 0 }))
            XCTAssertNil(numeric.regions); XCTAssertNil(numeric.inequalities); XCTAssertNil(numeric.target)
            XCTAssertFalse(numeric.solved); XCTAssertTrue(numeric.conflicts.isEmpty)
            XCTAssertEqual(generated, try response(request(band, seed, .evaluate, entries: puzzle.startEntries)))
            let edit = try XCTUnwrap(puzzle.givens.firstIndex(where: { $0 == nil }))
            var entries = puzzle.startEntries
            entries[edit] = n
            let changed = try XCTUnwrap(response(request(band, seed, .evaluate, entries: entries)).numeric)
            XCTAssertEqual(changed.conflicts, Rules.conflicts(in: puzzle, entries: entries).sorted())
            XCTAssertEqual(changed.rowClues, rows); XCTAssertEqual(changed.columnClues, columns)
            entries[edit] = nil
            XCTAssertEqual(generated, try response(request(band, seed, .evaluate, entries: entries)))
            if let locked = puzzle.givens.firstIndex(where: { $0 != nil }) {
                entries[locked] = nil
                XCTAssertEqual(Wire.execute(request(band, seed, .evaluate, entries: entries)).error, .invalidInput)
            }
            let terminal = try XCTUnwrap(response(request(band, seed, .evaluate, entries: puzzle.solution.map(Optional.some))).numeric)
            XCTAssertTrue(terminal.solved); XCTAssertTrue(terminal.conflicts.isEmpty)
            XCTAssertEqual(terminal.rowClues, rows); XCTAssertEqual(terminal.columnClues, columns)
            // A complete line violating an authentic visibility clue must
            // highlight the affected line, not leak the correct answer.
            let line = try XCTUnwrap(Skyscrapers.cluedLines(n: n, rows: rows, cols: columns).first { line in
                line.cells.contains(where: { puzzle.givens[$0] == nil }) &&
                line.cells.contains(where: { cell in
                    guard puzzle.givens[cell] == nil else { return false }
                    return (1...n).contains(where: { value in
                        var heights = line.cells.map { puzzle.solution[$0] }
                        heights[line.cells.firstIndex(of: cell)!] = value
                        return (line.front > 0 && Skyscrapers.visible(heights) != line.front) ||
                               (line.back > 0 && Skyscrapers.visible(heights.reversed()) != line.back)
                    })
                })
            })
            var wrong = puzzle.solution.map(Optional.some)
            var changedClue = false
            for cell in line.cells where puzzle.givens[cell] == nil {
                for value in 1...n {
                    wrong[cell] = value
                    let heights = line.cells.compactMap { wrong[$0] }
                    if (line.front > 0 && Skyscrapers.visible(heights) != line.front) ||
                       (line.back > 0 && Skyscrapers.visible(heights.reversed()) != line.back) {
                        changedClue = true; break
                    }
                }
                if changedClue { break }
                wrong[cell] = puzzle.solution[cell]
            }
            XCTAssertTrue(changedClue)
            let incorrect = try XCTUnwrap(response(request(band, seed, .evaluate, entries: wrong)).numeric)
            XCTAssertFalse(incorrect.solved)
            XCTAssertTrue(Set(line.cells).isSubset(of: Set(incorrect.conflicts)))
        }
    }

    func testEveryObservedGeometryAndActualAcceptedSeed() throws {
        let witnesses: [(Difficulty, UInt64, UInt64, Int, Int)] = [
            (.beginner, 1, 2982521431954371987, 4, 4),
            (.easy, 1, 1, 4, 5),
            (.easy, 23, 23, 6, 1),
            (.easy, 26, 26, 7, 3),
        ]
        for (band, root, accepted, size, clueCount) in witnesses {
            let generated = try response(request(band, root))
            let numeric = try XCTUnwrap(generated.numeric)
            let rows = try XCTUnwrap(numeric.rowClues)
            let cols = try XCTUnwrap(numeric.columnClues)
            XCTAssertEqual(generated.seed, String(accepted))
            XCTAssertEqual(numeric.size, size)
            XCTAssertEqual(numeric.symbols, Array(1...size))
            XCTAssertEqual(rows.count, size); XCTAssertEqual(cols.count, size)
            XCTAssertEqual((rows + cols).joined().filter { $0 > 0 }.count, clueCount)
            let puzzle = try XCTUnwrap(CalibratedPuzzleGenerator.replay(kind: .skyscrapers, difficulty: band, seed: accepted))
            XCTAssertEqual(numeric.givens, puzzle.givens)
            XCTAssertEqual(rows, puzzle.rowClues); XCTAssertEqual(cols, puzzle.columnClues)
            XCTAssertEqual(generated, try response(request(band, accepted, .evaluate, entries: puzzle.startEntries)))
            let edit = try XCTUnwrap(puzzle.givens.firstIndex(where: { $0 == nil }))
            var entries = puzzle.startEntries
            entries[edit] = size
            let after = try XCTUnwrap(response(request(band, accepted, .evaluate, entries: entries)).numeric)
            XCTAssertEqual(after.conflicts, Rules.conflicts(in: puzzle, entries: entries).sorted())
            entries[edit] = nil
            XCTAssertEqual(generated, try response(request(band, accepted, .evaluate, entries: entries)))
            entries[edit] = size + 1
            XCTAssertEqual(Wire.execute(request(band, accepted, .evaluate, entries: entries)).error, .invalidInput)
            let solved = try XCTUnwrap(response(request(band, accepted, .evaluate, entries: puzzle.solution.map(Optional.some))).numeric)
            XCTAssertTrue(solved.solved); XCTAssertTrue(solved.conflicts.isEmpty)
            XCTAssertEqual(solved.rowClues, rows); XCTAssertEqual(solved.columnClues, cols)
        }
    }

    func testRejectsInvalidInputsAndCallerClues() throws {
        for band in [Difficulty.medium,.hard,.expert] {
            XCTAssertEqual(Wire.execute(request(band, 1)).error, .unsupportedDifficulty)
        }
        for count in [0, 9, 25, 64, 100] {
            XCTAssertEqual(Wire.execute(request(.beginner, 1, .evaluate, entries: Array(repeating: nil, count: count))).error, .invalidInput)
        }
        for value in [0, -1, 5] {
            XCTAssertEqual(Wire.execute(request(.easy, 1, .evaluate, entries: Array(repeating: value, count: 16))).error, .invalidInput)
        }
        XCTAssertEqual(Wire.execute(request(.beginner, 1, .generate, entries: [])).error, .invalidInput)
        XCTAssertEqual(Wire.execute(request(.beginner, 1, .evaluate, entries: Array(repeating: nil, count: 16), inputs: [])).error, .invalidInput)
        for key in ["rowClues", "columnClues", "solution"] {
            let supplied = Data(("{\"schemaVersion\":2,\"family\":\"skyscrapers\",\"operation\":\"generate\",\"recipeVersion\":2,\"difficulty\":\"beginner\",\"seed\":\"1\",\""+key+"\":[]}").utf8)
            XCTAssertEqual(try JSONDecoder().decode(Wire.Response.self, from: Wire.handle(supplied)).error, .invalidRequest)
        }
    }
}
