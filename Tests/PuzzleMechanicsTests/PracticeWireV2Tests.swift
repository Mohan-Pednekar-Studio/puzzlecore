import Foundation
import XCTest
@testable import PuzzleMechanics

final class PracticeWireV2Tests: XCTestCase {
    typealias Wire = PracticeWireV2
    private func request(_ family: Wire.Family, _ level: Difficulty, _ seed: UInt64,
                         _ op: Wire.Operation = .generate, entries: [Int?]? = nil,
                         inputs: [Int]? = nil) -> Wire.Request {
        .init(family: family, operation: op, recipeVersion: family.recipeVersion,
              difficulty: level, seed: String(seed), entries: entries, inputs: inputs)
    }
    private func noAnswer(_ request: Wire.Request) throws -> Wire.Response {
        let data = Wire.handle(try JSONEncoder().encode(request))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        func rejectKeys(_ value: Any) {
            if let dict = value as? [String: Any] {
                XCTAssertFalse(dict.keys.contains { ["solution", "answer", "reward", "provider", "account"].contains($0.lowercased()) })
                for child in dict.values { rejectKeys(child) }
            } else if let array = value as? [Any] { for child in array { rejectKeys(child) } }
        }
        rejectKeys(object)
        return try JSONDecoder().decode(Wire.Response.self, from: data)
    }
    func testNumericRoutesUseAcceptedSeedAndActualEngineConflictAndCompletion() throws {
        for family in [Wire.Family.magicSquare, .knightsTour] {
            let kind: PuzzleKind = family == .magicSquare ? .magicSquare : .knightsTour
            let bands: [Difficulty] = family == .magicSquare ? [.beginner, .easy] : [.beginner, .easy, .medium, .hard]
            XCTAssertEqual(family.supportedDifficulties, CalibratedPuzzleGenerator.availableDifficulties(for: kind))
            for band in bands {
                let root: UInt64 = family == .magicSquare ? 12345 : 42
                let start = request(family, band, root)
                let generated = try noAnswer(start)
                let visible = try XCTUnwrap(generated.numeric)
                let seed = try XCTUnwrap(generated.seed.flatMap(UInt64.init))
                let puzzle = try XCTUnwrap(CalibratedPuzzleGenerator.replay(kind: kind, difficulty: band, seed: seed))
                XCTAssertEqual(visible.givens, puzzle.givens)
                XCTAssertEqual(visible.symbols, puzzle.symbols)
                XCTAssertNil(visible.regions, "Existing numeric families must omit Sudoku-only metadata")
                XCTAssertEqual(visible.target, family == .magicSquare ? puzzle.size * (puzzle.cellCount + 1) / 2 : nil)
                XCTAssertFalse(visible.solved)
                XCTAssertEqual(try noAnswer(request(family, band, seed, .evaluate, entries: puzzle.startEntries)), generated)
                var entries = puzzle.startEntries
                let blank = try XCTUnwrap(entries.firstIndex { $0 == nil })
                let given = try XCTUnwrap(entries.firstIndex { $0 != nil })
                entries[blank] = try XCTUnwrap(entries[given])
                let conflict = try XCTUnwrap(noAnswer(request(family, band, seed, .evaluate, entries: entries)).numeric)
                XCTAssertFalse(conflict.solved)
                XCTAssertEqual(conflict.conflicts, Rules.conflicts(in: puzzle, entries: entries).sorted())
                XCTAssertFalse(conflict.conflicts.isEmpty)
                entries[given] = nil
                XCTAssertEqual(Wire.execute(request(family, band, seed, .evaluate, entries: entries)).error, .invalidInput)
                let solved = try XCTUnwrap(noAnswer(request(family, band, seed, .evaluate, entries: puzzle.solution.map(Optional.some))).numeric)
                XCTAssertTrue(solved.solved)
                XCTAssertTrue(solved.conflicts.isEmpty)
            }
        }
    }
    func testTacticalRoutesReplayActualPlayerAndOpponentState() throws {
        for level in [Difficulty.beginner, .easy] {
            let rp = try XCTUnwrap((UInt64(1)...256).lazy.compactMap { RelaySowingPracticeGenerator.replay(recipeVersion: 1, difficulty: level, seed: $0) }.first)
            var relay = RelaySowingPracticeSession(puzzle: rp)
            let start = request(.relaySowing, level, rp.seed)
            let generated = try noAnswer(start)
            XCTAssertEqual(generated.relay?.pits, relay.pits)
            XCTAssertEqual(try noAnswer(request(.relaySowing, level, rp.seed, .evaluate, inputs: [])), generated)
            let pit = try XCTUnwrap(relay.legalPits.first)
            XCTAssertNotNil(relay.play(pit: pit))
            let move = request(.relaySowing, level, rp.seed, .evaluate, inputs: [pit])
            let after = try noAnswer(move)
            XCTAssertNotEqual(after, generated)
            XCTAssertEqual(after, try noAnswer(move))
            XCTAssertEqual(after.relay?.pits, relay.pits)
            XCTAssertEqual(after.relay?.held, relay.held)
            XCTAssertEqual(after.relay?.legalPits, relay.legalPits)
            XCTAssertEqual(after.relay?.remainingTurns, relay.turnsRemaining)
            XCTAssertEqual(after.relay?.status, relay.status.rawValue)
            XCTAssertEqual(Wire.execute(request(.relaySowing, level, rp.seed, .evaluate, inputs: [7])).error, .invalidInput)
            let mp = try XCTUnwrap((UInt64(1)...256).lazy.compactMap { MillPlacementGenerator.replay(recipeVersion: 1, difficulty: level, seed: $0) }.first)
            var mill = MillPlacementSession(puzzle: mp)
            let millStart = request(.millPlacement, level, mp.seed)
            let millGenerated = try noAnswer(millStart)
            XCTAssertEqual(millGenerated.mill?.player, mill.player)
            XCTAssertEqual(try noAnswer(request(.millPlacement, level, mp.seed, .evaluate, inputs: [])), millGenerated)
            let occupied = try XCTUnwrap(mill.player.first)
            XCTAssertEqual(Wire.execute(request(.millPlacement, level, mp.seed, .evaluate, inputs: [occupied])).error, .invalidInput)
            let point = try XCTUnwrap(mill.legal.first)
            XCTAssertNotNil(mill.play(point: point))
            let played = request(.millPlacement, level, mp.seed, .evaluate, inputs: [point])
            let millAfter = try noAnswer(played)
            XCTAssertNotEqual(millAfter, millGenerated)
            XCTAssertEqual(millAfter, try noAnswer(played))
            XCTAssertEqual(millAfter.mill?.player, mill.player)
            XCTAssertEqual(millAfter.mill?.defender, mill.defender)
            XCTAssertEqual(millAfter.mill?.legal, mill.legal)
            XCTAssertEqual(millAfter.mill?.remainingTurns, mill.remaining)
            XCTAssertEqual(millAfter.mill?.status, mill.status.rawValue)
        }
    }
    func testMalformedAndCrossRouteInputFailClosed() throws {
        for family in Wire.Family.allCases {
            for band in Difficulty.allCases where !family.supportedDifficulties.contains(band) {
                XCTAssertEqual(Wire.execute(request(family, band, 1)).error, .unsupportedDifficulty)
            }
            let admittedBand = try XCTUnwrap(family.supportedDifficulties.first)
            XCTAssertEqual(Wire.execute(.init(family: family, operation: .generate, recipeVersion: 99, difficulty: admittedBand, seed: "1")).error, .unsupportedRecipe)
            XCTAssertEqual(Wire.execute(.init(family: family, operation: .generate, recipeVersion: family.recipeVersion, difficulty: admittedBand, seed: "01")).error, .invalidSeed)
            XCTAssertEqual(Wire.execute(.init(family: family, operation: .generate, recipeVersion: family.recipeVersion, difficulty: admittedBand, seed: "18446744073709551616")).error, .invalidSeed)
            XCTAssertEqual(Wire.execute(request(family, admittedBand, 1, .generate, inputs: [])).error, .invalidInput)
            XCTAssertEqual(Wire.execute(request(family, admittedBand, 1, .evaluate)).error, .invalidInput)
            XCTAssertEqual(Wire.execute(.init(family: family, operation: .generate, recipeVersion: family.recipeVersion, difficulty: admittedBand, seed: "1", schemaVersion: 1)).error, .unsupportedSchema)
        }
        XCTAssertEqual(Wire.execute(request(.magicSquare, .beginner, 1, .evaluate, entries: [1], inputs: [0])).error, .invalidInput)
        XCTAssertEqual(Wire.execute(request(.millPlacement, .beginner, 1, .evaluate, entries: [1], inputs: [0])).error, .invalidInput)
        XCTAssertEqual(Wire.execute(request(.relaySowing, .beginner, 1, .evaluate, inputs: [0, 1])).error, .invalidInput)
        let malformed = Data(#"{"schemaVersion":2,"family":"magicSquare","operation":"generate","recipeVersion":2,"difficulty":"beginner","seed":"1","solution":[1]}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(Wire.Response.self, from: Wire.handle(malformed)).error, .invalidRequest)
        XCTAssertEqual(try JSONDecoder().decode(Wire.Response.self, from: Wire.handle(Data(repeating: 65, count: 4097))).error, .requestTooLarge)
        XCTAssertEqual(PracticeWire.schemaVersion, 1)
    }
    func testNewlyAdmittedV1FamilyNamesRetainLegacyCrossSchemaWireRejection() throws {
        for family in [Wire.Family.pandiagonal, .huntGraph] {
            for schema in [1, 99] {
                let raw = try JSONEncoder().encode(Wire.Request(family: family, operation: .generate,
                    recipeVersion: family.recipeVersion, difficulty: .beginner, seed: "18446744073709551615",
                    schemaVersion: schema))
                XCTAssertEqual(String(decoding: Wire.handle(raw), as: UTF8.self),
                    #"{"error":"invalidRequest","schemaVersion":2}"#)
            }
        }
        let knownV2 = Wire.Request(family:.magicSquare,operation:.generate,recipeVersion:2,
            difficulty:.beginner,seed:"1",schemaVersion:1)
        XCTAssertEqual(try JSONDecoder().decode(Wire.Response.self,from:Wire.handle(JSONEncoder().encode(knownV2))).error,
            .unsupportedSchema)
    }

}
