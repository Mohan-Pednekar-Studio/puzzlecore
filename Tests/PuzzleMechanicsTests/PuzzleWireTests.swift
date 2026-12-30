import Foundation
import PuzzleMechanics
import XCTest

final class PuzzleWireTests: XCTestCase {
    private func call(_ request: PuzzleWire.Request) throws -> PuzzleWire.Response {
        try JSONDecoder().decode(PuzzleWire.Response.self,
                                 from: PuzzleWire.handle(JSONEncoder().encode(request)))
    }

    func testLegacyFullBoardAndUnsignedSeedNeverLosePrecision() throws {
        let seed = UInt64.max
        let request = PuzzleWire.Request(operation: .generate, recipe: .legacyV1, kind: .magicSquare,
                                         difficulty: .beginner, seed: String(seed), size: 5)
        let direct = PuzzleGenerator.generate(kind: .magicSquare, difficulty: .beginner, seed: seed, size: 5)
        let response = try call(request)
        XCTAssertNil(response.error)
        let board = try XCTUnwrap(response.board)
        XCTAssertEqual(board.seed, String(direct.seed))
        XCTAssertEqual(board.id, direct.id)
        XCTAssertEqual(board.givens, direct.givens)
        XCTAssertEqual(board.solution, direct.solution)
        XCTAssertEqual(board.inequalities, direct.inequalities)
        XCTAssertEqual(board.layout, direct.layout)
        XCTAssertEqual(board.cages, direct.cages)
        XCTAssertEqual(board.rowClues, direct.rowClues)
        XCTAssertEqual(board.columnClues, direct.columnClues)
        XCTAssertTrue(PuzzleValidator.validate(direct).isValid)
        let replay = try call(.init(operation: .replay, recipe: .legacyV1, kind: .magicSquare,
                                    difficulty: .beginner, seed: board.seed, size: 5))
        XCTAssertEqual(replay, response)
        let json = try JSONEncoder().encode(request)
        XCTAssertEqual(PuzzleWire.handle(json), PuzzleWire.handle(json))
    }

    func testCalibratedAcceptedSeedReplaysWithoutDifficultyOrProvenanceChange() throws {
        let request = PuzzleWire.Request(operation: .generate, recipe: .calibratedV2,
                                         kind: .towerOfHanoi, difficulty: .easy, seed: "314")
        let direct = try XCTUnwrap(CalibratedPuzzleGenerator.generate(kind: .towerOfHanoi,
                                                                    difficulty: .easy, seed: 314))
        let response = try call(request)
        let board = try XCTUnwrap(response.board)
        XCTAssertEqual(board.id, direct.id)
        XCTAssertEqual(board.difficulty, direct.difficulty)
        XCTAssertEqual(board.seed, String(direct.seed))
        XCTAssertEqual(board.layout, direct.layout)
        XCTAssertEqual(board.calibratedRecipe?.sourceSeed, direct.calibratedRecipe.map { String($0.sourceSeed) })
        XCTAssertTrue(PuzzleValidator.validate(direct).isValid)
        XCTAssertEqual(response, try call(.init(operation: .replay, recipe: .calibratedV2,
                                               kind: board.kind, difficulty: board.difficulty, seed: board.seed)))
    }

    func testMalformedAndUnsupportedRequestsFailWithoutBoard() throws {
        let invalidSeeds = ["", "-1", "+1", "01", "1.0", "18446744073709551616", "１２"]
        for seed in invalidSeeds {
            let r = try call(.init(operation: .generate, recipe: .legacyV1, kind: .maze,
                                   difficulty: .easy, seed: seed))
            XCTAssertEqual(r.error, .invalidSeed)
            XCTAssertNil(r.board)
        }
        let badSize = try call(.init(operation: .generate, recipe: .legacyV1, kind: .maze,
                                    difficulty: .easy, seed: "1", size: Int.max))
        XCTAssertEqual(badSize.error, .unsupportedSize)
        XCTAssertNil(badSize.board)
        let unsupportedBand = try call(.init(operation: .generate, recipe: .calibratedV2,
                                            kind: .maze, difficulty: .expert, seed: "809"))
        XCTAssertEqual(unsupportedBand.error, .unsupportedDifficulty)
        XCTAssertNil(unsupportedBand.board)
        XCTAssertEqual(try call(.init(operation: .generate, recipe: .singularV2, kind: .nonogram,
                                     difficulty: .expert, seed: "1")).error, .unsupportedOperation)
        XCTAssertEqual(try call(.init(operation: .generate, recipe: .legacyV1, kind: .maze,
                                     difficulty: .easy, seed: "1", schemaVersion: 2)).error, .unsupportedSchema)

        for bytes in [Data("not json".utf8),
                      Data(#"{"schemaVersion":1,"operation":"generate","recipe":"legacyV1","kind":"maze","difficulty":"easy","seed":18446744073709551615}"#.utf8)] {
            let r = try JSONDecoder().decode(PuzzleWire.Response.self, from: PuzzleWire.handle(bytes))
            XCTAssertEqual(r.error, .invalidRequest)
            XCTAssertNil(r.board)
        }
        let oversized = Data(repeating: 0, count: PuzzleWire.maximumRequestBytes + 1)
        let r = try JSONDecoder().decode(PuzzleWire.Response.self, from: PuzzleWire.handle(oversized))
        XCTAssertEqual(r.error, .requestTooLarge)
        XCTAssertNil(r.board)
    }
}
