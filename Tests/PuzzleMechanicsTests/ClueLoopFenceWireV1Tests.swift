import Foundation
import XCTest
@testable import PuzzleMechanics

final class ClueLoopFenceWireV1Tests: XCTestCase {
    typealias Wire = ClueLoopFenceWireV1
    private func request(_ operation: String, seed: String = "42", difficulty: String = "beginner",
                         recipe: Int = 1, extras: [String: Any] = [:]) throws -> Data {
        var value: [String: Any] = ["schemaVersion": 1, "family": Wire.family, "operation": operation]
        if operation != "capabilities" {
            value["recipeVersion"] = recipe; value["seed"] = seed; value["difficulty"] = difficulty
        }
        value.merge(extras) { _, new in new }
        return try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
    }
    private func result(_ input: Data) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Wire.handle(input)) as? [String: Any])
    }
    private func error(_ input: Data) throws -> String? { try result(input)["error"] as? String }

    func testCapabilitiesAndCanonicalSeedGeometryProjection() throws {
        let c = try result(request("capabilities"))
        XCTAssertEqual(c["family"] as? String, Wire.family)
        XCTAssertEqual(c["supportedDifficulties"] as? [String], ["beginner", "easy"])
        XCTAssertEqual(c["maximumHistoryActions"] as? Int, 4096)
        XCTAssertEqual(c["maximumRequestBytes"] as? Int, 32768)
        let data = try request("generate", seed: String(UInt64.max))
        let first = Wire.handle(data)
        XCTAssertEqual(first, Wire.handle(data))
        let generated = try result(data)
        XCTAssertEqual(generated["seed"] as? String, String(UInt64.max))
        XCTAssertEqual(generated["history"] as? [[Int]], [])
        let board = try XCTUnwrap(generated["board"] as? [String: Any])
        XCTAssertEqual(board["rows"] as? Int, 3)
        XCTAssertEqual(board["columns"] as? Int, 3)
        XCTAssertEqual((board["vertices"] as? [[String: Int]])?.last, ["id": 15, "x": 3, "y": 3])
        XCTAssertEqual((board["edges"] as? [[String: Int]])?.first, ["id": 0, "from": 0, "to": 1])
        XCTAssertEqual((board["edges"] as? [[String: Int]])?.last, ["id": 23, "from": 11, "to": 15])
        XCTAssertEqual((board["clues"] as? [Any])?.count, 9)
        XCTAssertEqual(board["fixed"] as? [Int], board["marks"] as? [Int])
        XCTAssertEqual(board["solved"] as? Bool, false)
        XCTAssertFalse(String(decoding: first, as: UTF8.self).contains("solution"))
        XCTAssertFalse(String(decoding: first, as: UTF8.self).contains("answer"))
        XCTAssertFalse(String(decoding: first, as: UTF8.self).contains("occurrence"))
        XCTAssertEqual(first, Wire.handle(try request("open", seed: String(UInt64.max), extras: ["history": []])))
    }

    func testActualActionsReplayUndoRestartAndConflictProjection() throws {
        let puzzle = try XCTUnwrap(ClueLoopFence.generate(difficulty: .beginner, seed: 42))
        let solution = ClueLoopFence.marks(try XCTUnwrap(ClueLoopFence.matches(puzzle.clues, puzzle.fixed).first))
        var history: [[Int]] = []
        let editable = try XCTUnwrap(puzzle.fixed.indices.first(where: { puzzle.fixed[$0] == .unset }))
        let wrong = solution[editable] == .selected ? 1 : 2
        let wrongResult = try result(request("mark", extras: ["history": history, "input": [editable, wrong]]))
        history = try XCTUnwrap(wrongResult["history"] as? [[Int]])
        XCTAssertEqual(history, [[editable, wrong]])
        XCTAssertEqual(Wire.handle(try request("open", extras: ["history": history])),
                       Wire.handle(try request("mark", extras: ["history": [], "input": [editable, wrong]])))
        XCTAssertEqual(try error(request("mark", extras: ["history": history, "input": [editable, wrong]])), "moveUnavailable")
        let undone = try result(request("undo", extras: ["history": history]))
        XCTAssertEqual(undone["history"] as? [[Int]], [])
        XCTAssertEqual(Wire.handle(try request("restart", extras: ["history": history])), Wire.handle(try request("generate")))
        history = []
        for edge in solution.indices where solution[edge] == .selected && puzzle.fixed[edge] == .unset {
            let r = try result(request("mark", extras: ["history": history, "input": [edge, 2]]))
            history = try XCTUnwrap(r["history"] as? [[Int]])
        }
        let finished = try result(request("open", extras: ["history": history]))
        let board = try XCTUnwrap(finished["board"] as? [String: Any])
        XCTAssertEqual(board["solved"] as? Bool, true)
        XCTAssertEqual(board["canUndo"] as? Bool, true)
        XCTAssertEqual(board["editableEdgeIDs"] as? [Int], [])
        XCTAssertEqual(board["clueConflicts"] as? [Int], [])
        XCTAssertEqual(board["vertexConflicts"] as? [Int], [])
        XCTAssertEqual(try error(request("mark", extras: ["history": history, "input": [editable, wrong]])), "moveUnavailable")
        XCTAssertEqual(try error(request("open", extras: ["history": history + [[editable, wrong]]])), "invalidInput")
        XCTAssertEqual((try result(request("undo", extras: ["history": history]))["board"] as? [String: Any])?["solved"] as? Bool, false)

        // Real, unambiguous direct clue conflict: mark all editable edges
        // around a non-4 clue selected, unless that edge is fixed excluded.
        var session = ClueLoopSession(puzzle: puzzle)
        let target = try XCTUnwrap(ClueLoopFence.cells.first { cell in
            guard let clue = puzzle.clues[cell.id], clue < 4 else { return false }
            return cell.edges.filter { puzzle.fixed[$0] != .excluded }.count > clue
        })
        for edge in target.edges where puzzle.fixed[edge] == .unset {
            XCTAssertTrue(session.apply(.init(edge: edge, mark: .selected)))
        }
        let projected = ClueLoopPresentation(session: session)
        XCTAssertTrue(projected.clueConflicts.contains(target.id))
        let encoded = session.inputs.map { [$0.edge, ClueLoopWireMark($0.mark).rawValue] }
        let wireBoard = try XCTUnwrap(result(request("open", extras: ["history": encoded]))["board"] as? [String: Any])
        XCTAssertEqual(wireBoard["clueConflicts"] as? [Int], projected.clueConflicts)
    }

    func testFull4096ActionHistoryAndByteBound() throws {
        let puzzle = try XCTUnwrap(ClueLoopFence.generate(difficulty: .beginner, seed: 42))
        XCTAssertEqual(puzzle.fixed[23], .unset)
        let history = (0..<Wire.maximumHistoryActions).map { [23, $0 % 2 == 0 ? 1 : 0] }
        let full = try request("open", extras: ["history": history])
        XCTAssertGreaterThan(full.count, 28_000)
        XCTAssertLessThanOrEqual(full.count, Wire.maximumRequestBytes)
        let response = Wire.handle(full)
        XCTAssertLessThanOrEqual(response.count, Wire.maximumResponseBytes)
        let value = try result(full)
        XCTAssertEqual(value["history"] as? [[Int]], history)
        XCTAssertEqual((value["board"] as? [String: Any])?["editableEdgeIDs"] as? [Int], [])
        XCTAssertEqual(try error(request("mark", extras: ["history": history, "input": [23, 1]])), "moveUnavailable")
        XCTAssertEqual((try result(request("undo", extras: ["history": history]))["history"] as? [[Int]])?.count, 4095)
        XCTAssertEqual(Wire.handle(try request("restart", extras: ["history": history])), Wire.handle(try request("generate")))
        XCTAssertNotNil(try error(request("open", extras: ["history": history + [[23, 1]]])))
        let padded = full + Data(repeating: 32, count: Wire.maximumRequestBytes - full.count)
        XCTAssertEqual(Wire.handle(padded), response)
        XCTAssertEqual(try error(padded + Data([32])), "requestTooLarge")
    }

    func testExactMalformedIdentityAndIntegerTokensFailClosed() throws {
        let baseline = try request("generate")
        let baselineResponse = Wire.handle(baseline)
        for seed in ["00", "01", "-1", "+1", "18446744073709551616", "1.0", ""] {
            XCTAssertNotNil(try error(request("generate", seed: seed)))
        }
        XCTAssertEqual(try error(request("generate", difficulty: "medium")), "unsupportedDifficulty")
        XCTAssertEqual(try error(request("generate", recipe: 2)), "unsupportedRecipe")
        for extras: [String: Any] in [["occurrence": "today"], ["solution": []], ["history": []],
                                     ["schemaVersion": 2], ["family": "pictureJigsaw"], ["seed": 42]] {
            XCTAssertNotNil(try error(request("generate", extras: extras)))
        }
        for raw in ["[23,-1]", "[23,1.0]", "[23,true]", "[23,1e0]", "[23,01]", "[23,3]",
                    "[24,1]", "[23]", "[23,1,0]", "{\"edge\":23,\"mark\":1}"] {
            let input = Data("{\"schemaVersion\":1,\"family\":\"clueLoopFence\",\"operation\":\"mark\",\"recipeVersion\":1,\"difficulty\":\"beginner\",\"seed\":\"42\",\"history\":[],\"input\":\(raw)}".utf8)
            XCTAssertNotNil(try error(input), raw)
        }
        let duplicate = Data("{\"schemaVersion\":1,\"schemaVersion\":1,\"family\":\"clueLoopFence\",\"operation\":\"capabilities\"}".utf8)
        XCTAssertNotNil(try error(duplicate))
        XCTAssertNotNil(try error(request("restart", extras: ["history": [[23, 1], [23, 1]]])))
        XCTAssertNotNil(try error(request("undo", extras: ["history": []])))
        XCTAssertEqual(Wire.handle(baseline), baselineResponse)
    }

    func testCrossWidthMalformedIntegerTokensFailIdentically() throws {
        let raws = [
            #"{"schemaVersion":2147483648,"family":"clueLoopFence","operation":"capabilities"}"#,
            #"{"schemaVersion":1,"family":"clueLoopFence","operation":"generate","recipeVersion":2147483648,"difficulty":"beginner","seed":"42"}"#,
            #"{"schemaVersion":1,"family":"clueLoopFence","operation":"mark","recipeVersion":1,"difficulty":"beginner","seed":"42","history":[],"input":[2147483648,1]}"#,
            #"{"schemaVersion":1,"family":"clueLoopFence","operation":"mark","recipeVersion":1,"difficulty":"beginner","seed":"42","history":[],"input":[23,2147483648]}"#
        ]
        let invalid = Data(#"{"error":"invalidRequest","schemaVersion":1}"#.utf8)
        for raw in raws { XCTAssertEqual(Wire.handle(Data(raw.utf8)), invalid) }
        var defaultParser = StrictPracticeJSON.Parser(bytes: Array("2147483648".utf8))
        if Int.bitWidth > 32 { XCTAssertNotNil(defaultParser.document()) }
        else { XCTAssertNil(defaultParser.document()) }
    }

    func testOldStrictParserDefaultArrayBoundIsUnchanged() {
        let array49 = Data(("[" + Array(repeating: "0", count: 49).joined(separator: ",") + "]").utf8)
        let array50 = Data(("[" + Array(repeating: "0", count: 50).joined(separator: ",") + "]").utf8)
        var a = StrictPracticeJSON.Parser(bytes: Array(array49))
        var b = StrictPracticeJSON.Parser(bytes: Array(array50))
        XCTAssertNotNil(a.document())
        XCTAssertNil(b.document())
    }
}
