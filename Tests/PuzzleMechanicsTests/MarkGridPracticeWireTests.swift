import Foundation
import XCTest
@testable import PuzzleMechanics

final class MarkGridPracticeWireTests: XCTestCase {
    private typealias Wire = PracticeWireV2
    private let families: [(Wire.Family, PuzzleKind)] = [
        (.nonogram, .nonogram), (.queens, .queens), (.lightUp, .lightUp), (.loneNumbers, .loneNumbers)
    ]

    func testEveryQualifiedMarkGridHasSharedGenerationReplayAndVisibleClues() throws {
        let root: UInt64 = 20270102
        for (family, kind) in families {
            XCTAssertEqual(family.supportedDifficulties, CalibratedPuzzleGenerator.availableDifficulties(for: kind))
            for band in family.supportedDifficulties {
                let request = Wire.Request(family: family, operation: .generate, recipeVersion: family.recipeVersion,
                                           difficulty: band, seed: String(root))
                let answer = try XCTUnwrap(CalibratedPuzzleGenerator.generate(kind: kind, difficulty: band, seed: root), "\(kind) \(band)")
                let generated = Wire.execute(request)
                let board = try XCTUnwrap(generated.markGrid, "\(kind) \(band): \(String(describing: generated.error))")
                XCTAssertEqual(generated.seed, String(answer.seed))
                XCTAssertEqual(board.size, answer.size)
                XCTAssertEqual(board.symbols, [0,1])
                XCTAssertEqual(board.givens, answer.givens)
                XCTAssertFalse(board.solved)
                XCTAssertNil(generated.numeric)
                let data = try JSONEncoder().encode(generated)
                let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String:Any])
                let mark = try XCTUnwrap(json["markGrid"] as? [String:Any])
                XCTAssertFalse(mark.keys.contains("solution"))
                XCTAssertFalse(mark.keys.contains("answer"))
                switch kind {
                case .nonogram:
                    XCTAssertEqual(board.rowClues, answer.rowClues)
                    XCTAssertEqual(board.columnClues, answer.columnClues)
                    XCTAssertNil(board.layout); XCTAssertNil(board.litCells)
                case .queens:
                    XCTAssertNil(board.rowClues); XCTAssertNil(board.layout); XCTAssertNil(board.litCells)
                case .lightUp:
                    XCTAssertEqual(board.layout, answer.layout)
                    XCTAssertEqual(board.litCells, Rules.litCells(in: answer, entries: answer.startEntries).sorted())
                case .loneNumbers:
                    XCTAssertEqual(board.layout, answer.layout); XCTAssertNil(board.litCells)
                default: XCTFail("Unexpected mark grid")
                }
                func evaluate(_ entries: [Int?]) -> Wire.Response {
                    Wire.execute(.init(family: family, operation: .evaluate, recipeVersion: family.recipeVersion,
                                       difficulty: band, seed: String(answer.seed), entries: entries))
                }
                XCTAssertEqual(evaluate(answer.startEntries).markGrid, board)
                // Native semantics: a cross and a blank are both unmarked.
                let marked = answer.solution.indices.map { i -> Int? in answer.givens[i] ?? (answer.solution[i] == 1 ? 1 : nil) }
                XCTAssertTrue(try XCTUnwrap(evaluate(marked).markGrid).solved)
                let explicit = answer.solution.map(Optional.some)
                XCTAssertTrue(try XCTUnwrap(evaluate(explicit).markGrid).solved)
                var wrong = marked
                let cell = try XCTUnwrap(answer.solution.indices.first(where: { answer.givens[$0] == nil && answer.solution[$0] == 0 }))
                wrong[cell] = 1
                let wrongBoard = try XCTUnwrap(evaluate(wrong).markGrid)
                XCTAssertFalse(wrongBoard.solved)
                XCTAssertEqual(wrongBoard.conflicts, Rules.conflicts(in: answer, entries: wrong).sorted())
                if kind == .lightUp {
                    XCTAssertEqual(wrongBoard.litCells, Rules.litCells(in: answer, entries: wrong).sorted())
                }
                wrong[cell] = 2
                XCTAssertEqual(evaluate(wrong).error, .invalidInput)
                XCTAssertEqual(evaluate([nil]).error, .invalidInput)
                if let given = answer.givens.firstIndex(where: { $0 != nil }) {
                    var altered = marked; altered[given] = answer.givens[given] == 1 ? 0 : 1
                    XCTAssertEqual(evaluate(altered).error, .invalidInput)
                }
            }
        }
    }
}
