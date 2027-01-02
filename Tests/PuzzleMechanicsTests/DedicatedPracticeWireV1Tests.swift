import Foundation
import XCTest
@testable import PuzzleMechanics

final class DedicatedPracticeWireV1Tests: XCTestCase {
    typealias Wire = DedicatedPracticeWireV1
    private func direct(_ family: DedicatedPracticeFamily, _ data: Data) -> Data {
        switch family {
        case .clueLoopFence: ClueLoopFenceWireV1.handle(data)
        case .bridgeNetwork: BridgeNetworkWireV1.handle(data)
        }
    }
    private func request(_ family: DedicatedPracticeFamily, _ operation: String,
                         difficulty: String = "beginner", seed: String = "42",
                         extras: [String: Any] = [:]) throws -> Data {
        var values: [String: Any] = ["family":family.rawValue,"schemaVersion":1,"operation":operation]
        if operation != "capabilities" {
            values["recipeVersion"]=1;values["difficulty"]=difficulty;values["seed"]=seed
        }
        values.merge(extras) { _, new in new }
        return try JSONSerialization.data(withJSONObject: values, options:[.sortedKeys])
    }
    private func object(_ data: Data) throws -> [String:Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with:data) as? [String:Any])
    }
    private func assertParity(_ family: DedicatedPracticeFamily, _ data: Data,
                              file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(Wire.handle(data),direct(family,data),file:file,line:line)
        XCTAssertEqual(Wire.handle(data,expectedFamily:family),direct(family,data),file:file,line:line)
    }
    func testActualDedicatedDescriptorDerivedFromBothCapabilities() throws {
        let descriptor = try XCTUnwrap(DedicatedPracticeDescriptor.snapshot())
        XCTAssertEqual(descriptor.schemaVersion,1)
        XCTAssertEqual(descriptor.families.map(\.family),[.clueLoopFence,.bridgeNetwork])
        for entry in descriptor.families {
            let raw = try request(entry.family,"capabilities")
            assertParity(entry.family,raw)
            let value = try object(direct(entry.family,raw))
            XCTAssertEqual(value["family"] as? String,entry.family.rawValue)
            XCTAssertEqual(value["schemaVersion"] as? Int,entry.schemaVersion)
            XCTAssertEqual(value["recipeVersion"] as? Int,entry.recipeVersion)
            XCTAssertEqual(value["supportedDifficulties"] as? [String],entry.supportedDifficulties.map(\.rawValue))
            XCTAssertEqual(entry.supportedDifficulties,[.beginner,.easy])
            XCTAssertEqual(value["maximumHistoryActions"] as? Int,entry.maximumHistoryActions)
            XCTAssertEqual(value["maximumRequestBytes"] as? Int,entry.maximumRequestBytes)
            XCTAssertEqual(value["maximumResponseBytes"] as? Int,entry.maximumResponseBytes)
        }
        let bytes = try XCTUnwrap(DedicatedPracticeDescriptor.encodedJSON())
        XCTAssertEqual(bytes,DedicatedPracticeDescriptor.encodedJSON())
        XCTAssertEqual(Set(try object(bytes).keys),["schemaVersion","families"])
        XCTAssertFalse(String(decoding:bytes,as:UTF8.self).contains("product"))
    }

    func testRawDirectParityBothBandsRealActionsUndoRestartAndMaxSeed() throws {
        for family in DedicatedPracticeFamily.allCases {
            for band in ["beginner","easy"] {
                let generate = try request(family,"generate",difficulty:band,seed:String(UInt64.max))
                assertParity(family,generate)
                XCTAssertEqual(try object(Wire.handle(generate))["seed"] as? String,String(UInt64.max))
                let root = try request(family,"generate",difficulty:band)
                assertParity(family,root)
                let board = try XCTUnwrap(try object(Wire.handle(root))["board"] as? [String:Any])
                let edge: Int
                if family == .clueLoopFence {
                    edge = try XCTUnwrap((board["editableEdgeIDs"] as? [Int])?.first)
                } else { edge = 0 }
                let action = [edge,1], history=[action]
                let op = family == .clueLoopFence ? "mark" : "setCount"
                let move = try request(family,op,difficulty:band,extras:["history":[],"input":action])
                assertParity(family,move)
                XCTAssertEqual(try object(Wire.handle(move))["history"] as? [[Int]],history)
                let open = try request(family,"open",difficulty:band,extras:["history":history])
                assertParity(family,open)
                XCTAssertEqual(Wire.handle(move),Wire.handle(open))
                for operation in ["undo","restart"] {
                    let data = try request(family,operation,difficulty:band,extras:["history":history])
                    assertParity(family,data)
                    XCTAssertEqual(Wire.handle(data),Wire.handle(root))
                }
                // Whitespace and original input key order remain legal: no
                // dispatcher rewrite of the actual raw input.
                assertParity(family,Data([32,10])+move+Data([13,32]))
                let wrong = family == .clueLoopFence ? "setCount" : "mark"
                let unexpected = try request(family,wrong,difficulty:band,extras:["history":[],"input":action])
                assertParity(family,unexpected)
                XCTAssertNotNil(try object(Wire.handle(unexpected))["error"])
            }
        }
    }

    func testStrictInputOnlyRecordRoundTripAndActualReplay() throws {
        for family in DedicatedPracticeFamily.allCases {
            let root = try request(family,"generate")
            let board = try XCTUnwrap(try object(Wire.handle(root))["board"] as? [String:Any])
            let edge = family == .clueLoopFence ? try XCTUnwrap((board["editableEdgeIDs"] as? [Int])?.first) : 0
            let history=[[edge,2],[edge,0]]
            let record=try XCTUnwrap(DedicatedPracticeRecord.validate(family:family,schemaVersion:1,
                recipeVersion:1,difficulty:.beginner,seed:"42",history:history))
            let bytes=try XCTUnwrap(record.encodedJSON())
            XCTAssertEqual(Set(try object(bytes).keys),["family","schemaVersion","recipeVersion","difficulty","seed","history"])
            XCTAssertEqual(DedicatedPracticeRecord.decode(bytes,expectedFamily:family),record)
            let other: DedicatedPracticeFamily = family == .clueLoopFence ? .bridgeNetwork : .clueLoopFence
            XCTAssertNil(DedicatedPracticeRecord.decode(bytes,expectedFamily:other))
            let open=try XCTUnwrap(record.openRequest())
            assertParity(family,open)
            XCTAssertEqual(try object(Wire.handle(open))["history"] as? [[Int]],history)
            XCTAssertNil(DedicatedPracticeRecord.validate(family:family,schemaVersion:1,
                recipeVersion:2,difficulty:.beginner,seed:"42",history:history))
            XCTAssertNil(DedicatedPracticeRecord.validate(family:family,schemaVersion:1,
                recipeVersion:1,difficulty:.medium,seed:"42",history:[]))
            XCTAssertNil(DedicatedPracticeRecord.validate(family:family,schemaVersion:1,
                recipeVersion:1,difficulty:.beginner,seed:"42",history:[[edge,2],[edge,2]]))
            XCTAssertNil(DedicatedPracticeRecord.validate(family:family,schemaVersion:1,
                recipeVersion:1,difficulty:.beginner,seed:"42",history:[[99,2]]))
            for seed in ["00","01","+42","-1","18446744073709551616","42\n"] {
                XCTAssertNil(DedicatedPracticeRecord.validate(family:family,schemaVersion:1,
                    recipeVersion:1,difficulty:.beginner,seed:seed,history:[]))
            }
        }
        let exact=try XCTUnwrap(DedicatedPracticeRecord.validate(family:.bridgeNetwork,schemaVersion:1,
            recipeVersion:1,difficulty:.easy,seed:String(UInt64.max),history:[]))
        XCTAssertEqual(exact.seed,String(UInt64.max))
    }

    func testFullHistoryAndOversizeExactExistingBehavior() throws {
        for family in DedicatedPracticeFamily.allCases {
            let edge = family == .clueLoopFence ? 23 : 0
            let history=(0..<4096).map{[edge,$0%2 == 0 ? 1 : 0]}
            let record = try XCTUnwrap(DedicatedPracticeRecord.validate(family:family,schemaVersion:1,
                recipeVersion:1,difficulty:.beginner,seed:"42",history:history))
            let bytes=try XCTUnwrap(record.encodedJSON()), open=try XCTUnwrap(record.openRequest())
            XCTAssertEqual(DedicatedPracticeRecord.decode(bytes,expectedFamily:family),record)
            XCTAssertEqual(try object(Wire.handle(open))["history"] as? [[Int]],history)
            let max=Wire.maximumRequestBytes
            let padded=open+Data(repeating:32,count:max-open.count)
            assertParity(family,padded)
            XCTAssertEqual(Wire.handle(padded),Wire.handle(open))
            assertParity(family,padded+Data([32]))
            XCTAssertEqual(try object(Wire.handle(padded+Data([32])))["error"] as? String,"requestTooLarge")
            XCTAssertNil(DedicatedPracticeRecord.validate(family:family,schemaVersion:1,recipeVersion:1,
                difficulty:.beginner,seed:"42",history:history+[[edge,1]]))
        }
    }

    func testMalformedUnknownCrossFamilyAndDowngradeFailClosed() throws {
        let bridge=try request(.bridgeNetwork,"generate")
        let invalid=Data(#"{"error":"invalidRequest","schemaVersion":1}"#.utf8)
        XCTAssertEqual(Wire.handle(bridge,expectedFamily:.clueLoopFence),invalid)
        for family in DedicatedPracticeFamily.allCases {
            for extra:[String:Any] in [["schemaVersion":0],["schemaVersion":2],["recipeVersion":2],
                ["difficulty":"hard"],["seed":42],["occurrence":"today"],["solution":[]]] {
                let data=try request(family,"generate",extras:extra)
                assertParity(family,data)
                XCTAssertNotNil(try object(Wire.handle(data))["error"])
            }
            let raw=Data("{\"family\":\"\(family.rawValue)\",\"family\":\"bridgeNetwork\",\"schemaVersion\":1,\"operation\":\"capabilities\"}".utf8)
            assertParity(family,raw);XCTAssertEqual(Wire.handle(raw),invalid)
            let badInteger=Data("{\"family\":\"\(family.rawValue)\",\"schemaVersion\":2147483648,\"operation\":\"capabilities\"}".utf8)
            assertParity(family,badInteger);XCTAssertEqual(Wire.handle(badInteger),invalid)
        }
        for family in ["loopTree","pictureJigsaw","sudoku","unknown"] {
            XCTAssertEqual(Wire.handle(Data("{\"family\":\"\(family)\",\"schemaVersion\":1,\"operation\":\"capabilities\"}".utf8)),invalid)
        }
        for suffix in [",\"occurrence\":\"x\"",",\"schemaVersion\":1",",\"solution\":[]"] {
            let raw=Data(("{\"family\":\"bridgeNetwork\",\"schemaVersion\":1,\"recipeVersion\":1,\"difficulty\":\"beginner\",\"seed\":\"42\",\"history\":[]"+suffix+"}").utf8)
            XCTAssertNil(DedicatedPracticeRecord.decode(raw,expectedFamily:.bridgeNetwork))
        }
        for h in ["[[0,1.0]]","[[0,true]]","[[0,-1]]","[[0,2147483648]]","[[0,1,2]]"] {
            let raw=Data("{\"family\":\"bridgeNetwork\",\"schemaVersion\":1,\"recipeVersion\":1,\"difficulty\":\"beginner\",\"seed\":\"42\",\"history\":\(h)}".utf8)
            XCTAssertNil(DedicatedPracticeRecord.decode(raw,expectedFamily:.bridgeNetwork))
        }
    }
}
