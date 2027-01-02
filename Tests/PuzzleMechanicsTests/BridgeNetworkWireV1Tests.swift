import Foundation
import XCTest
@testable import PuzzleMechanics

final class BridgeNetworkWireV1Tests: XCTestCase {
    typealias Wire = BridgeNetworkWireV1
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
    private func board(_ response: Data) throws -> [String: Any] {
        try XCTUnwrap(result(response)["board"] as? [String: Any])
    }
    func testCapabilitiesAndGeometryCanonicalSeeds() throws {
        let c = try result(request("capabilities"))
        XCTAssertEqual(c["family"] as? String, "bridgeNetwork")
        XCTAssertEqual(c["supportedDifficulties"] as? [String], ["beginner", "easy"])
        XCTAssertEqual(c["size"] as? Int, 5)
        XCTAssertEqual(c["countEncoding"] as? [String: Int], ["none": 0, "single": 1, "double": 2])
        XCTAssertEqual(c["maximumHistoryActions"] as? Int, 4096)
        XCTAssertEqual(c["maximumRequestBytes"] as? Int, 32768)
        XCTAssertEqual(c["maximumResponseBytes"] as? Int, 65536)
        for difficulty in BridgeNetwork.supportedDifficulties {
            for seed in [UInt64(42), UInt64.max] {
                let input = try request("generate", seed: String(seed), difficulty: difficulty.rawValue)
                let payload = Wire.handle(input), value = try result(input), view = try board(input)
                let puzzle = try XCTUnwrap(BridgeNetwork.generate(difficulty: difficulty, seed: seed))
                XCTAssertEqual(payload, Wire.handle(input))
                XCTAssertEqual(value["seed"] as? String, String(seed))
                XCTAssertEqual(value["history"] as? [[Int]], [])
                XCTAssertEqual(Set(value.keys), ["family","schemaVersion","recipeVersion","difficulty","seed","history","board"])
                XCTAssertEqual(Set(view.keys), ["size","islands","edges","counts","legalCounts","islandConflicts","solved","canUndo"])
                XCTAssertEqual(view["islands"] as? [[String: Int]], puzzle.islands.map { ["id":$0.id,"row":$0.row,"column":$0.column,"clue":$0.clue] })
                XCTAssertEqual(view["edges"] as? [[String: Int]], puzzle.edges.map { ["id":$0.id,"from":$0.from,"to":$0.to] })
                XCTAssertEqual(view["counts"] as? [Int], Array(repeating:0,count:puzzle.edges.count))
                XCTAssertEqual(view["legalCounts"] as? [[Int]], Array(repeating:[1,2],count:puzzle.edges.count))
                XCTAssertEqual(payload, Wire.handle(try request("open", seed: String(seed), difficulty: difficulty.rawValue, extras:["history":[]])))
            }
        }
    }
    func testRealBothBandTerminalPlayReplayUndoRestart() throws {
        let witnesses: [(Difficulty,[Int])] = [(.beginner,[1,2,1,1,1,0,2,1]), (.easy,[2,1,1,1,1,1,2,1,0,1])]
        for (difficulty, counts) in witnesses {
            var history = [[Int]]()
            for e in counts.indices where counts[e] > 0 {
                let action = [e,counts[e]]
                let move = try request("setCount", difficulty: difficulty.rawValue, extras:["history":history,"input":action])
                let moved = try result(move)
                history.append(action)
                XCTAssertEqual(moved["history"] as? [[Int]], history)
                let open = try request("open", difficulty: difficulty.rawValue, extras:["history":history])
                XCTAssertEqual(Wire.handle(move), Wire.handle(open))
            }
            let open = try request("open", difficulty: difficulty.rawValue, extras:["history":history])
            let view = try board(open)
            XCTAssertEqual(view["counts"] as? [Int], counts)
            XCTAssertEqual(view["solved"] as? Bool,true)
            XCTAssertEqual(view["canUndo"] as? Bool,true)
            XCTAssertEqual(view["islandConflicts"] as? [Int],[])
            XCTAssertEqual(view["legalCounts"] as? [[Int]],Array(repeating:[],count:counts.count))
            XCTAssertEqual(try error(request("setCount", difficulty:difficulty.rawValue,extras:["history":history,"input":[0,0]])),"moveUnavailable")
            XCTAssertEqual(try error(request("open", difficulty:difficulty.rawValue,extras:["history":history+[[0,0]]])),"invalidInput")
            XCTAssertEqual(try board(request("undo", difficulty:difficulty.rawValue,extras:["history":history]))["solved"] as? Bool,false)
            XCTAssertEqual(Wire.handle(try request("restart", difficulty:difficulty.rawValue,extras:["history":history])),Wire.handle(try request("generate",difficulty:difficulty.rawValue)))
        }
    }
    func testCrossingAndDirectConflictUseExistingSession() throws {
        let p = try XCTUnwrap((0..<32).compactMap { BridgeNetwork.generate(difficulty:.easy,seed:UInt64($0)) }.first { $0.graph?.crossings.contains(where: { !$0.isEmpty }) == true })
        let graph = try XCTUnwrap(p.graph)
        let crossing = try XCTUnwrap(graph.crossings.indices.first(where:{ !graph.crossings[$0].isEmpty }))
        let second = try XCTUnwrap(graph.crossings[crossing].first)
        let history = [[crossing,1]]
        let view = try board(request("open",seed:String(p.seed),difficulty:"easy",extras:["history":history]))
        XCTAssertEqual((view["legalCounts"] as? [[Int]])?[second],[])
        XCTAssertEqual(try error(request("setCount",seed:String(p.seed),difficulty:"easy",extras:["history":history,"input":[second,1]])),"moveUnavailable")
        XCTAssertEqual(try error(request("restart",seed:String(p.seed),difficulty:"easy",extras:["history":history+[[second,1]]])),"invalidInput")
        XCTAssertEqual(try error(request("setCount",seed:String(p.seed),difficulty:"easy",extras:["history":history,"input":[crossing,1]])),"moveUnavailable")
        XCTAssertEqual(try board(request("setCount",seed:String(p.seed),difficulty:"easy",extras:["history":history,"input":[crossing,0]]))["counts"] as? [Int],Array(repeating:0,count:p.edges.count))
        let anchor = try XCTUnwrap(BridgeNetwork.generate(difficulty:.beginner,seed:42))
        let anchorGraph = try XCTUnwrap(anchor.graph)
        let target = try XCTUnwrap(anchor.islands.first(where: { $0.clue == 1 }))
        let edge = try XCTUnwrap(anchorGraph.incident[target.id].first)
        let filled = try board(request("setCount",extras:["history":[],"input":[edge,2]]))
        XCTAssertTrue((filled["islandConflicts"] as? [Int])?.contains(target.id) == true)
        XCTAssertEqual(filled["solved"] as? Bool,false)
    }
    func testFullHistoryAndRequestResponseBounds() throws {
        // Choose a genuine generated edge with a two-digit ID to exercise
        // worst-case compact history length; no completed board can arise on one edge.
        var seed: UInt64 = 0
        var candidate = BridgeNetwork.generate(difficulty:.easy,seed:seed)
        while seed < 256 && (candidate?.edges.count ?? 0) <= 10 {
            seed += 1; candidate = BridgeNetwork.generate(difficulty:.easy,seed:seed)
        }
        let puzzle = try XCTUnwrap(candidate)
        XCTAssertGreaterThan(puzzle.edges.count,10)
        let history = (0..<Wire.maximumHistoryActions).map { [10,$0 % 2 == 0 ? 2 : 0] }
        let full = try request("open",seed:String(seed),difficulty:"easy",extras:["history":history])
        let response = Wire.handle(full)
        XCTAssertGreaterThan(full.count,28_000)
        XCTAssertLessThanOrEqual(full.count,Wire.maximumRequestBytes)
        XCTAssertLessThanOrEqual(response.count,Wire.maximumResponseBytes)
        XCTAssertEqual(try result(full)["history"] as? [[Int]],history)
        XCTAssertEqual(try board(full)["legalCounts"] as? [[Int]],Array(repeating:[],count:puzzle.edges.count))
        XCTAssertEqual(try error(request("setCount",seed:String(seed),difficulty:"easy",extras:["history":history,"input":[10,1]])),"moveUnavailable")
        XCTAssertEqual((try result(request("undo",seed:String(seed),difficulty:"easy",extras:["history":history]))["history"] as? [[Int]])?.count,4095)
        XCTAssertEqual(Wire.handle(try request("restart",seed:String(seed),difficulty:"easy",extras:["history":history])),Wire.handle(try request("generate",seed:String(seed),difficulty:"easy")))
        XCTAssertNotNil(try error(request("open",seed:String(seed),difficulty:"easy",extras:["history":history+[[10,1]]])))
        let padded = full+Data(repeating:32,count:Wire.maximumRequestBytes-full.count)
        XCTAssertEqual(Wire.handle(padded),response)
        XCTAssertEqual(try error(padded+Data([32])),"requestTooLarge")
    }
    func testMalformedInputsTokensAndOldParserBounds() throws {
        for seed in ["00","01","+1","-1","18446744073709551616","1.0",""] { XCTAssertNotNil(try error(request("generate",seed:seed))) }
        XCTAssertEqual(try error(request("generate",difficulty:"medium")),"unsupportedDifficulty")
        XCTAssertEqual(try error(request("generate",recipe:2)),"unsupportedRecipe")
        for extra: [String:Any] in [["schemaVersion":2],["seed":42],["family":"clueLoopFence"],["history":[]],["occurrence":"today"],["answer":[]]] { XCTAssertNotNil(try error(request("generate",extras:extra))) }
        for raw in ["[0,-1]","[0,1.0]","[0,true]","[0,1e0]","[0,01]","[0,3]","[8,1]","[2147483648,1]","[0,2147483648]","[0]","[0,1,2]","{\"edge\":0,\"count\":1}"] {
            let data = Data("{\"schemaVersion\":1,\"family\":\"bridgeNetwork\",\"operation\":\"setCount\",\"recipeVersion\":1,\"difficulty\":\"beginner\",\"seed\":\"42\",\"history\":[],\"input\":\(raw)}".utf8)
            XCTAssertNotNil(try error(data),raw)
        }
        XCTAssertEqual(try error(Data(#"{"schemaVersion":1,"schemaVersion":1,"family":"bridgeNetwork","operation":"capabilities"}"#.utf8)),"invalidRequest")
        XCTAssertEqual(try error(Data(#"{"schemaVersion":2147483648,"family":"bridgeNetwork","operation":"capabilities"}"#.utf8)),"invalidRequest")
        XCTAssertEqual(try error(request("undo",extras:["history":[]])),"moveUnavailable")
        XCTAssertEqual(try error(request("open",extras:["history":[[0,1],[0,1]]])),"invalidInput")
        var a = StrictPracticeJSON.Parser(bytes:Array(("["+Array(repeating:"0",count:49).joined(separator:",")+"]").utf8))
        var b = StrictPracticeJSON.Parser(bytes:Array(("["+Array(repeating:"0",count:50).joined(separator:",")+"]").utf8))
        XCTAssertNotNil(a.document()); XCTAssertNil(b.document())
    }
}
