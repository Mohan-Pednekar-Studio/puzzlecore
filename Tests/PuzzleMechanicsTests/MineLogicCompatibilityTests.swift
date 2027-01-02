import Foundation
import XCTest
import PuzzleMechanics

final class MineLogicCompatibilityTests:XCTestCase {
    // Snapshots of the original product generator's exact canonical sorted
    // JSON for existing legacy and calibrated recipes. No answer is on wire.
    private let prior:[String:UInt64]=[
        "legacy/beginner/1": 0xb53af066aa65491f,
        "legacy/beginner/3": 0x9d93dbd7d7c043b2,
        "legacy/beginner/42": 0x506b6577b1ef87c8,
        "legacy/easy/1": 0xf33ec0f090f0fd2d,
        "legacy/easy/3": 0x7e77a9e0e35d4d0c,
        "legacy/easy/42": 0xc5cf6b232e7516ff,
        "legacy/medium/1": 0x1276dbcfb91d7f2e,
        "legacy/medium/3": 0x0755d7c15a91d363,
        "legacy/medium/42": 0xed96b23064ea4237,
        "legacy/hard/1": 0x03f7f19162530b86,
        "legacy/hard/3": 0x19d8adda1a96a6c3,
        "legacy/hard/42": 0xae1fca69f1cf2542,
        "legacy/expert/1": 0x62fdb2680df631ec,
        "legacy/expert/3": 0x980164feb81bacf9,
        "legacy/expert/42": 0x82bae2f021202619,
        "qualified/beginner/1": 0xecc7c54075ac441e,
        "qualified/beginner/3": 0xb01730011ac80f53,
        "qualified/beginner/42": 0x33bb5a8367b4c357,
        "qualified/beginner/12648430": 0x0a28617c7d91fd56,
        "qualified/easy/1": 0xa0c74448e1d5efc3,
        "qualified/easy/3": 0x81b3a4606a02a679,
        "qualified/easy/42": 0xd2a3b3115a99048b,
        "qualified/easy/12648430": 0x640a3387863df4dc,
    ]
    private func digest(_ bytes:Data)->UInt64 {
        bytes.reduce(UInt64(14695981039346656037)){($0 ^ UInt64($1)) &* 1099511628211}
    }
    func testOriginalSeedRecipesAndQualifiedReplayRemainByteIdentical() throws {
        let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
        for (key,expected) in prior {
            let parts=key.split(separator:"/"),band=try XCTUnwrap(Difficulty(rawValue:String(parts[1]))),seed=try XCTUnwrap(UInt64(parts[2]))
            let p:Puzzle?
            if parts[0]=="legacy" {p=PuzzleGenerator.generate(kind:.mineLogic,difficulty:band,seed:seed)}
            else {p=CalibratedPuzzleGenerator.generate(kind:.mineLogic,difficulty:band,seed:seed)}
            let bytes=try p.map{try encoder.encode($0)} ?? Data("nil".utf8)
            XCTAssertEqual(digest(bytes),expected,key)
            if let p,parts[0]=="qualified" {XCTAssertEqual(p,CalibratedPuzzleGenerator.replay(kind:.mineLogic,difficulty:band,seed:p.seed))}
        }
    }

    func testPublicInputOnlyMarkGridBothQualifiedBands() throws {
        let family=PracticeWireV2.Family.mineLogic
        XCTAssertEqual(family.supportedDifficulties,[.beginner,.easy])
        for band in family.supportedDifficulties {
            let generated=PracticeWireV2.execute(.init(family:family,operation:.generate,recipeVersion:2,difficulty:band,seed:"12648430"))
            let board=try XCTUnwrap(generated.markGrid),accepted=try XCTUnwrap(generated.seed)
            let layout=try XCTUnwrap(board.layout)
            XCTAssertEqual(board.symbols,[0,1])
            XCTAssertEqual(layout.count,board.size*board.size)
            XCTAssertTrue(zip(layout,board.givens).allSatisfy{$0 == -1 ? $1 == nil : $1 == 0})
            XCTAssertFalse(String(decoding:try JSONEncoder().encode(generated),as:UTF8.self).contains("solution"))
            let blank=PracticeWireV2.execute(.init(family:family,operation:.evaluate,recipeVersion:2,difficulty:band,seed:accepted,entries:board.givens))
            XCTAssertEqual(blank.markGrid,board)
            var input=board.givens
            let cell=try XCTUnwrap(input.firstIndex(where:{$0==nil}))
            input[cell]=1
            let evaluated=PracticeWireV2.execute(.init(family:family,operation:.evaluate,recipeVersion:2,difficulty:band,seed:accepted,entries:input))
            XCTAssertNil(evaluated.error)
            let replay=try XCTUnwrap(CalibratedPuzzleGenerator.replay(kind:.mineLogic,difficulty:band,seed:UInt64(accepted)!))
            XCTAssertEqual(evaluated.markGrid?.conflicts,Rules.conflicts(in:replay,entries:input).sorted())
            // Terminal proof is a host-only witness, never emitted from the wire.
            let solved=PracticeWireV2.execute(.init(family:family,operation:.evaluate,recipeVersion:2,difficulty:band,seed:accepted,entries:replay.solution.map(Optional.some)))
            XCTAssertEqual(solved.markGrid?.solved,true)
            let locked=try XCTUnwrap(board.givens.firstIndex(where:{$0 != nil}))
            input[locked]=1
            let bad=PracticeWireV2.execute(.init(family:family,operation:.evaluate,recipeVersion:2,difficulty:band,seed:accepted,entries:input))
            XCTAssertEqual(bad.error,.invalidInput)
        }
        let wrongSchema=Data(#"{"schemaVersion":1,"recipeVersion":2,"family":"mineLogic","difficulty":"beginner","seed":"1","operation":"generate"}"#.utf8)
        XCTAssertEqual(String(decoding:PracticeWireV2.handle(wrongSchema),as:UTF8.self),#"{"error":"invalidRequest","schemaVersion":2}"#)
    }
}
