import Foundation
import XCTest
@testable import PuzzleMechanics

final class PracticeWireV2NumberPyramidTests: XCTestCase {
    private typealias Wire = PracticeWireV2
    private func request(_ band: Difficulty, _ seed: UInt64, _ op: Wire.Operation = .generate,
                         entries: [Int?]? = nil, inputs: [Int]? = nil, recipe: Int = 1) -> Wire.Request {
        .init(family: .numberPyramid, operation: op, recipeVersion: recipe, difficulty: band,
              seed: String(seed), entries: entries, inputs: inputs)
    }
    private func response(_ request: Wire.Request) throws -> Wire.Response {
        let raw = Wire.handle(try JSONEncoder().encode(request))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: raw) as? [String: Any])
        if let pyramid = json["pyramid"] as? [String: Any] {
            XCTAssertEqual(Set(json.keys), ["schemaVersion","family","recipeVersion","difficulty","seed","pyramid"])
            XCTAssertEqual(Set(pyramid.keys), ["rows","maximumValue","givens","sums","conflicts","solved"])
        }
        return try JSONDecoder().decode(Wire.Response.self, from: raw)
    }
    func testBothBandsUseActualTriangularGeometryAndRuleCompletion() throws {
        XCTAssertEqual(Wire.Family.numberPyramid.supportedDifficulties, [.beginner, .easy])
        for difficulty in [Difficulty.beginner, .easy] {
            for seed in [UInt64(1), 7, 40] {
                let puzzle = try XCTUnwrap(NumberPyramidGenerator.replay(recipeVersion: 1, difficulty: difficulty, seed: seed))
                let initial = try response(request(difficulty, seed))
                let board = try XCTUnwrap(initial.pyramid)
                XCTAssertEqual(initial.seed, String(seed))
                XCTAssertEqual(board.rows, 5)
                XCTAssertEqual(board.givens, puzzle.givens)
                XCTAssertEqual(board.givens.count, 15)
                XCTAssertEqual(board.maximumValue, 144)
                XCTAssertEqual(board.sums, NumberPyramidGenerator.sums)
                XCTAssertEqual(board.sums.count, 10)
                XCTAssertFalse(board.solved)
                XCTAssertEqual(try response(request(difficulty,seed,.evaluate,entries:puzzle.givens)), initial)
                var entries = puzzle.solution.map(Optional.some)
                XCTAssertTrue(try response(request(difficulty,seed,.evaluate,entries:entries)).pyramid?.solved == true)
                let blank = try XCTUnwrap(puzzle.givens.firstIndex(of: nil))
                let old = try XCTUnwrap(entries[blank])
                entries[blank] = old == 144 ? old - 1 : old + 1
                let wrong = try XCTUnwrap(response(request(difficulty,seed,.evaluate,entries:entries)).pyramid)
                XCTAssertFalse(wrong.solved)
                XCTAssertEqual(wrong.conflicts, puzzle.conflicts(entries).sorted())
                XCTAssertTrue(wrong.conflicts.contains(blank))
                let given = try XCTUnwrap(puzzle.givens.firstIndex(where: { $0 != nil }))
                entries[given] = nil
                XCTAssertEqual(Wire.execute(request(difficulty,seed,.evaluate,entries:entries)).error, .invalidInput)
            }
        }
    }
    func testBadShapesAndUnsupportedRoutesFailClosed() {
        XCTAssertEqual(Wire.execute(request(.medium,1)).error,.unsupportedDifficulty)
        XCTAssertEqual(Wire.execute(request(.beginner,1,recipe:2)).error,.unsupportedRecipe)
        XCTAssertEqual(Wire.execute(request(.beginner,1,inputs:[])).error,.invalidInput)
        XCTAssertEqual(Wire.execute(request(.beginner,1,.evaluate,entries:Array(repeating:nil,count:14))).error,.invalidInput)
        XCTAssertEqual(Wire.execute(request(.beginner,1,.evaluate,entries:Array(repeating:145,count:15))).error,.invalidInput)
        XCTAssertEqual(Wire.execute(request(.beginner,1,.evaluate,entries:Array(repeating:0,count:15))).error,.invalidInput)
        XCTAssertEqual(Wire.execute(request(.beginner,1,.evaluate,inputs:[])).error,.invalidInput)
    }
}
