import Foundation
import XCTest
@testable import PuzzleMechanics

final class PracticeCheckV1Tests: XCTestCase {
    private let record = String(repeating: "a", count: 64)
    private func snapshot(_ p: Puzzle, _ entries: [Int?]) -> [String: Any] {
        ["family":"cageMath", "recipeVersion":2, "difficulty":p.difficulty.rawValue,
         "seed":String(p.seed), "recordIdentity":record,
         "entries":entries.map { $0.map { $0 as Any } ?? NSNull() }]
    }
    private func request(_ snapshot: [String:Any], operation: String = "check",
                         preview: [String:Any]? = nil, confirmed: Bool? = nil) -> [String:Any] {
        var body = snapshot
        body["operation"] = operation; body["schemaVersion"] = 1
        body["preview"] = preview; body["confirmed"] = confirmed
        return body
    }
    private func send(_ body: [String:Any]) throws -> [String:Any] {
        let response = PracticeCheckV1.handle(try JSONSerialization.data(withJSONObject:body))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: response) as? [String:Any])
    }
    private func reject(_ raw: String) throws {
        let result = try XCTUnwrap(JSONSerialization.jsonObject(with:PracticeCheckV1.handle(Data(raw.utf8))) as? [String:Any])
        XCTAssertEqual(Set(result.keys), ["error","schemaVersion"])
        XCTAssertEqual(result["schemaVersion"] as? Int,1)
    }
    private func rejected(_ request: [String:Any]) throws {
        XCTAssertEqual(Set(try send(request).keys), ["error","schemaVersion"])
    }

    func testTrueWrongCountAndConfirmedRemovalPreserveCorrectAndLockedCells() throws {
        for (band, seed): (Difficulty, UInt64) in [(.beginner,1),(.easy,42),(.easy,597),(.easy,748012510176087423),(.hard,8680445821701490871),
            (.easy,770891538066463109),(.easy,9),(.easy,10),(.easy,15),(.easy,26)] {
            let puzzle = try XCTUnwrap(CalibratedPuzzleGenerator.replay(kind:.cageMath,difficulty:band,seed:seed))
            XCTAssertEqual(puzzle.seed,seed)
            let blanks = puzzle.givens.indices.filter { puzzle.givens[$0] == nil }
            XCTAssertGreaterThanOrEqual(blanks.count,3)
            var entries = puzzle.startEntries
            let correct = blanks[0], wrong = blanks[1]
            entries[correct] = puzzle.solution[correct]
            entries[wrong] = puzzle.solution[wrong] == 1 ? 2 : 1

            let current = snapshot(puzzle,entries)
            let peek = try send(request(current))
            XCTAssertEqual(Set(peek.keys), ["schemaVersion","wrongCount"])
            XCTAssertEqual(peek["wrongCount"] as? Int,1)
            XCTAssertEqual(try send(request(snapshot(puzzle,puzzle.startEntries)))["wrongCount"] as? Int,0)
            XCTAssertEqual(try send(request(snapshot(puzzle,puzzle.solution.map(Optional.some))))["wrongCount"] as? Int,0)

            var preview = current
            preview["wrongCount"] = 1
            let result = try send(request(current,operation:"removeWrong",preview:preview,confirmed:true))
            XCTAssertEqual(Set(result.keys), ["entries","schemaVersion"])
            let sanitized = try XCTUnwrap(result["entries"] as? [Any])
            var expected = entries; expected[wrong] = nil
            XCTAssertEqual(sanitized.map { $0 as? Int },expected)
            XCTAssertEqual(expected[correct],puzzle.solution[correct])
            XCTAssertEqual(try send(request(current))["wrongCount"] as? Int,1,"preview/remove do not mutate any record")
            try rejected(request(current,operation:"removeWrong",preview:preview,confirmed:false))
            try rejected(request(current,operation:"removeWrong",preview:preview))
            try rejected(request(current,operation:"removeWrong",confirmed:true))
            preview["wrongCount"] = 0
            try rejected(request(current,operation:"removeWrong",preview:preview,confirmed:true))
            preview["wrongCount"] = 1
            for (key,value): (String,Any) in [
                ("family","sumCages"),("recipeVersion",3),("difficulty","easy"),("seed","0"),
                ("recordIdentity",String(repeating:"b",count:64)),("entries",snapshot(puzzle,expected)["entries"]!)
            ] where current[key] as? String != value as? String || key == "entries" || key == "recipeVersion" {
                var stale = preview; stale[key] = value
                // For already-easy boards skip equal-band value.
                if key == "difficulty" && band == .easy { continue }
                try rejected(request(current,operation:"removeWrong",preview:stale,confirmed:true))
            }
            // Locked cells cannot be altered or omitted; Cage Math may have
            // no givens for a particular recipe, so test when present.
            if let given = puzzle.givens.firstIndex(where:{$0 != nil}) {
                var invalid = entries; invalid[given] = nil
                try rejected(request(snapshot(puzzle,invalid)))
            }

            // A locally plausible but globally wrong singleton can have no
            // current rule conflict. Check compares the unique solution,
            // not the conflict list. Find one such actual fixture.
            if band == .beginner {
                var found = false
                for index in blanks {
                    for value in puzzle.symbols where value != puzzle.solution[index] {
                        var isolated = puzzle.startEntries; isolated[index] = value
                        if Rules.conflicts(in:puzzle,entries:isolated).isEmpty {
                            XCTAssertEqual(try send(request(snapshot(puzzle,isolated)))["wrongCount"] as? Int,1)
                            found = true; break
                        }
                    }
                    if found { break }
                }
                XCTAssertTrue(found)
            }
        }
    }

    func testStrictSchemaDuplicateTokensAndUnsupportedShapes() throws {
        let p = try XCTUnwrap(CalibratedPuzzleGenerator.replay(kind:.cageMath,difficulty:.beginner,seed:1))
        let current = snapshot(p,p.startEntries)
        let good = request(current)
        XCTAssertEqual(try send(good)["wrongCount"] as? Int,0)
        let raw = String(decoding:try JSONSerialization.data(withJSONObject:good,options:[.sortedKeys]),as:UTF8.self)
        for keyValue in [#""schemaVersion":2,"#,#""\u0066amily":"cageMath","#,#""extra":null,"#,#""solution":[],"#] {
            try reject("{" + keyValue + raw.dropFirst())
        }
        try reject(raw.replacingOccurrences(of:#""schemaVersion":1"#,with:#""schemaVersion":1.0"#))
        try reject(raw.replacingOccurrences(of:#""schemaVersion":1"#,with:#""schemaVersion":true"#))
        try reject(raw.replacingOccurrences(of:#""schemaVersion":1"#,with:#""schemaVersion":01"#))
        try reject(raw+" trailing")
        try reject(String(repeating:" ",count:4097))
        for (field,value): (String,Any) in [
            ("family","sudoku"),("recipeVersion",1),("difficulty","medium"),
            ("seed","01"),("recordIdentity",String(repeating:"A",count:64)),("recordIdentity","short"),
            ("entries",Array(repeating:NSNull(),count:25)),("entries",[true as Any] + Array(repeating:NSNull() as Any,count:15))
        ] {
            var bad = good; bad[field] = value; try rejected(bad)
        }
        var oversized = good; oversized["entries"] = Array(repeating:NSNull(),count:50)
        try rejected(oversized)
        var preview = current; preview["wrongCount"] = 0
        let removal = request(current,operation:"removeWrong",preview:preview,confirmed:true)
        let valid = String(decoding:try JSONSerialization.data(withJSONObject:removal,options:[.sortedKeys]),as:UTF8.self)
        try reject(valid.replacingOccurrences(of:#""preview":{"#,with:#""preview":{"wrongCount":0,"#))
        XCTAssertEqual(Set(try send(removal).keys), ["entries","schemaVersion"])

        // Known generate fallback root cannot be used as accepted replay.
        let accepted = try XCTUnwrap(CalibratedPuzzleGenerator.replay(kind:.cageMath,difficulty:.easy,seed:748012510176087423))
        var unaccepted = request(snapshot(accepted,accepted.startEntries)); unaccepted["seed"] = "25"
        try rejected(unaccepted)

        // Distinct endpoint and unchanged v2 action vocabulary.
        XCTAssertNotNil((try JSONSerialization.jsonObject(with:PracticeWireV2.handle(Data(raw.utf8))) as? [String:Any])?["error"])
        let v2 = PracticeWireV2.Request(family:.cageMath,operation:.evaluate,recipeVersion:2,difficulty:.beginner,seed:"1",entries:p.startEntries)
        let v2Data = try JSONEncoder().encode(v2), before = PracticeWireV2.handle(v2Data)
        _ = PracticeCheckV1.handle(Data(raw.utf8))
        XCTAssertEqual(PracticeWireV2.handle(v2Data),before)
        XCTAssertNotNil((try JSONSerialization.jsonObject(with:PracticeCheckV1.handle(v2Data)) as? [String:Any])?["error"])
    }
}
