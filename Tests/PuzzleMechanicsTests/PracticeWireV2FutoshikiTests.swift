import Foundation
import XCTest
@testable import PuzzleMechanics

final class PracticeWireV2FutoshikiTests: XCTestCase {
    private typealias Wire = PracticeWireV2

    private func request(_ band: Difficulty, _ seed: UInt64, _ operation: Wire.Operation = .generate,
                         entries: [Int?]? = nil, inputs: [Int]? = nil) -> Wire.Request {
        .init(family: .futoshiki, operation: operation, recipeVersion: 2, difficulty: band,
              seed: String(seed), entries: entries, inputs: inputs)
    }

    private func response(_ request: Wire.Request) throws -> Wire.Response {
        let raw = Wire.handle(try JSONEncoder().encode(request))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: raw) as? [String: Any])
        if let numeric = json["numeric"] as? [String: Any] {
            XCTAssertEqual(Set(json.keys), ["schemaVersion", "family", "recipeVersion", "difficulty", "seed", "numeric"])
            XCTAssertEqual(Set(numeric.keys), ["size", "symbols", "givens", "inequalities", "conflicts", "solved"])
            let signs = try XCTUnwrap(numeric["inequalities"] as? [[String: Int]])
            for sign in signs { XCTAssertEqual(Set(sign.keys), ["less", "greater"]) }
        }
        return try JSONDecoder().decode(Wire.Response.self, from: raw)
    }

    func testActualCalibratedSignsReplayAndCompletion() throws {
        XCTAssertEqual(Wire.Family.futoshiki.supportedDifficulties, [.beginner, .easy])
        XCTAssertEqual(Wire.Family.futoshiki.recipeVersion, CalibratedPuzzleGenerator.version)
        for band in [Difficulty.beginner, .easy] {
            var witness: Wire.Response?
            // Search a fixed bounded sequence; do not pretend these are pre-measured roots.
            for root in UInt64(1)...8 {
                let candidate = try response(request(band, root))
                if candidate.numeric != nil { witness = candidate; break }
                XCTAssertEqual(candidate.error, .unavailable)
            }
            let generated = try XCTUnwrap(witness, "No actual Futoshiki witness for \(band)")
            let visible = try XCTUnwrap(generated.numeric)
            let signs = try XCTUnwrap(visible.inequalities)
            let seed = try XCTUnwrap(generated.seed.flatMap(UInt64.init))
            let puzzle = try XCTUnwrap(CalibratedPuzzleGenerator.replay(kind: .futoshiki, difficulty: band, seed: seed))
            let n = puzzle.size
            XCTAssertTrue((band == .beginner ? [4, 5] : [5, 6, 7]).contains(n))
            XCTAssertEqual(generated.family, .futoshiki)
            XCTAssertEqual(generated.difficulty, band)
            XCTAssertEqual(generated.recipeVersion, 2)
            XCTAssertEqual(visible.size, n)
            XCTAssertEqual(visible.symbols, Array(1...n))
            XCTAssertEqual(visible.givens, puzzle.givens)
            XCTAssertEqual(signs, puzzle.inequalities)
            XCTAssertFalse(signs.isEmpty)
            XCTAssertLessThanOrEqual(signs.count, 2*n*(n-1))
            XCTAssertNil(visible.target); XCTAssertNil(visible.regions)
            XCTAssertNil(generated.error); XCTAssertNil(generated.relay); XCTAssertNil(generated.mill)
            XCTAssertFalse(visible.solved); XCTAssertTrue(visible.conflicts.isEmpty)
            var pairs = Set<Int>()
            for sign in signs {
                XCTAssertTrue((0..<(n*n)).contains(sign.less))
                XCTAssertTrue((0..<(n*n)).contains(sign.greater))
                XCTAssertEqual(abs(sign.less/n-sign.greater/n)+abs(sign.less%n-sign.greater%n), 1)
                XCTAssertTrue(pairs.insert(min(sign.less,sign.greater)*n*n+max(sign.less,sign.greater)).inserted)
            }
            XCTAssertEqual(generated, try response(request(band, seed, .evaluate, entries: puzzle.startEntries)))
            let blank = try XCTUnwrap(puzzle.givens.firstIndex(where: { $0 == nil }))
            var entries = puzzle.startEntries
            entries[blank] = n
            let entered = try XCTUnwrap(response(request(band, seed, .evaluate, entries: entries)).numeric)
            XCTAssertEqual(entered.conflicts, Rules.conflicts(in: puzzle, entries: entries).sorted())
            entries[blank] = nil
            XCTAssertEqual(generated, try response(request(band, seed, .evaluate, entries: entries)))
            // Reverse a real directed sign using only mutable entries; locked clues stay fixed.
            let sign = try XCTUnwrap(signs.first(where: { puzzle.givens[$0.less] == nil || puzzle.givens[$0.greater] == nil }))
            if puzzle.givens[sign.less] == nil { entries[sign.less] = n }
            if puzzle.givens[sign.greater] == nil { entries[sign.greater] = 1 }
            let wrong = try XCTUnwrap(response(request(band, seed, .evaluate, entries: entries)).numeric)
            XCTAssertFalse(wrong.solved)
            XCTAssertEqual(wrong.conflicts, Rules.conflicts(in: puzzle, entries: entries).sorted())
            XCTAssertTrue(wrong.conflicts.contains(sign.less)); XCTAssertTrue(wrong.conflicts.contains(sign.greater))
            XCTAssertEqual(wrong.inequalities, signs)
            if let locked = puzzle.givens.firstIndex(where: { $0 != nil }) {
                entries = puzzle.startEntries; entries[locked] = nil
                XCTAssertEqual(Wire.execute(request(band, seed, .evaluate, entries: entries)).error, .invalidInput)
            }
            let solved = try XCTUnwrap(response(request(band, seed, .evaluate, entries: puzzle.solution.map(Optional.some))).numeric)
            XCTAssertTrue(solved.solved); XCTAssertTrue(solved.conflicts.isEmpty)
            XCTAssertEqual(solved.inequalities, signs)
        }
    }

    func testInvalidShapesSymbolsAndCallerCluesFailClosed() throws {
        for band in [Difficulty.medium, .hard, .expert] {
            XCTAssertEqual(Wire.execute(request(band, 1)).error, .unsupportedDifficulty)
        }
        for (band, count) in [(Difficulty.beginner,36),(.beginner,49),(.easy,16),(.easy,64)] {
            XCTAssertEqual(Wire.execute(request(band, 1, .evaluate, entries: Array(repeating: nil, count: count))).error, .invalidInput)
        }
        for value in [0, -1, 5] {
            XCTAssertEqual(Wire.execute(request(.beginner, 1, .evaluate, entries: Array(repeating: value, count: 16))).error, .invalidInput)
        }
        XCTAssertEqual(Wire.execute(request(.beginner, 1, .generate, entries: [])).error, .invalidInput)
        XCTAssertEqual(Wire.execute(request(.beginner, 1, .evaluate, entries: Array(repeating: nil, count: 16), inputs: [])).error, .invalidInput)
        for key in ["inequalities", "solution"] {
            let supplied = Data(("{\"schemaVersion\":2,\"family\":\"futoshiki\",\"operation\":\"generate\",\"recipeVersion\":2,\"difficulty\":\"beginner\",\"seed\":\"1\",\""+key+"\":[]}").utf8)
            XCTAssertEqual(try JSONDecoder().decode(Wire.Response.self, from: Wire.handle(supplied)).error, .invalidRequest)
        }
    }

    func testEveryObservedBandAndGeometryWitness() throws {
        // These roots and accepted seeds were measured through the exact C/JNI
        // V2 boundary, including an Easy root that advances to a different seed.
        let witnesses: [(Difficulty, UInt64, Int, UInt64, Int)] = [
            (.beginner, 1, 4, 1, 12),
            (.beginner, 3, 5, 3, 16),
            (.easy, 1, 5, 6795701859273343231, 16),
            (.easy, 9, 6, 9, 8),
            (.easy, 51, 7, 51, 11)
        ]
        for (band, root, size, accepted, signCount) in witnesses {
            let generated = try response(request(band, root))
            let numeric = try XCTUnwrap(generated.numeric)
            let signs = try XCTUnwrap(numeric.inequalities)
            XCTAssertEqual(generated.seed, String(accepted))
            XCTAssertEqual(numeric.size, size)
            XCTAssertEqual(numeric.symbols, Array(1...size))
            XCTAssertEqual(signs.count, signCount)
            XCTAssertEqual(numeric.givens.count, size*size)
            let witness = try XCTUnwrap(CalibratedPuzzleGenerator.replay(kind: .futoshiki, difficulty: band, seed: accepted))
            XCTAssertEqual(numeric.givens, witness.givens)
            XCTAssertEqual(signs, witness.inequalities)
            XCTAssertEqual(generated, try response(request(band, accepted, .evaluate, entries: witness.startEntries)))

            let editable = try XCTUnwrap(witness.givens.firstIndex(where: { $0 == nil }))
            var entries = witness.startEntries
            entries[editable] = size
            let edited = try XCTUnwrap(response(request(band, accepted, .evaluate, entries: entries)).numeric)
            XCTAssertEqual(edited.conflicts, Rules.conflicts(in: witness, entries: entries).sorted())
            entries[editable] = nil
            XCTAssertEqual(generated, try response(request(band, accepted, .evaluate, entries: entries)))
            for invalidSymbol in [0, size+1] {
                entries[editable] = invalidSymbol
                XCTAssertEqual(Wire.execute(request(band, accepted, .evaluate, entries: entries)).error, .invalidInput)
            }
            XCTAssertEqual(Wire.execute(request(band, accepted, .evaluate, entries: Array(repeating: nil, count: size*size-1))).error, .invalidInput)
            let locked = try XCTUnwrap(witness.givens.firstIndex(where: { $0 != nil }))
            entries = witness.startEntries
            entries[locked] = nil
            XCTAssertEqual(Wire.execute(request(band, accepted, .evaluate, entries: entries)).error, .invalidInput)

            // Exercise the genuine inequality conflict and exact terminal solve;
            // the local test witness never appears in a generated V2 response.
            let sign = try XCTUnwrap(signs.first(where: { witness.givens[$0.less] == nil || witness.givens[$0.greater] == nil }))
            entries = witness.solution.map(Optional.some)
            if witness.givens[sign.less] == nil { entries[sign.less] = witness.solution[sign.greater] }
            else { entries[sign.greater] = witness.solution[sign.less] }
            let conflicting = try XCTUnwrap(response(request(band, accepted, .evaluate, entries: entries)).numeric)
            XCTAssertFalse(conflicting.solved)
            XCTAssertTrue(conflicting.conflicts.contains(sign.less))
            XCTAssertTrue(conflicting.conflicts.contains(sign.greater))
            let terminal = try XCTUnwrap(response(request(band, accepted, .evaluate, entries: witness.solution.map(Optional.some))).numeric)
            XCTAssertTrue(terminal.solved)
            XCTAssertTrue(terminal.conflicts.isEmpty)
            XCTAssertEqual(terminal.inequalities, signs)
        }
    }
}
