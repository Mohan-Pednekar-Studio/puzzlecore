import Foundation
import XCTest
@testable import PuzzleMechanics

final class MoveBoardPracticeWireTests: XCTestCase {
    private typealias W=PracticeWireV2
    let families:[(PracticeWireV2.Family,PuzzleKind)] = [
        (.pegSolitaire,.pegSolitaire),(.sowing,.sowing),(.storehouseSowing,.storehouseSowing),
        (.towerOfHanoi,.towerOfHanoi),(.waterJugs,.waterJugs),(.slidingTiles,.slidingTiles)
    ]
    func testAllCalibratedMoveBoardsPreserveActualLegalHistoryAndTerminalState()throws{
        let root:UInt64=20270102
        for (family,kind) in families {
            XCTAssertEqual(family.supportedDifficulties,CalibratedPuzzleGenerator.availableDifficulties(for:kind))
            for band in family.supportedDifficulties {
                let p=try XCTUnwrap(CalibratedPuzzleGenerator.generate(kind:kind,difficulty:band,seed:root),"\(kind) \(band)")
                let generated=W.execute(.init(family:family,operation:.generate,recipeVersion:family.recipeVersion,difficulty:band,seed:String(root)))
                let initial=try XCTUnwrap(generated.moveBoard,"\(kind) \(band) \(String(describing:generated.error))")
                XCTAssertEqual(generated.seed,String(p.seed));XCTAssertEqual(initial.entries,p.startEntries);XCTAssertEqual(initial.layout,p.layout)
                XCTAssertEqual(initial.moveLimit,p.moveLimit);XCTAssertEqual(initial.movesMade,0)
                XCTAssertFalse(initial.solved);XCTAssertFalse(initial.stuck)
                XCTAssertEqual(initial.legal,MoveRules.legalMoves(in:p,entries:p.startEntries).map { .init(from:$0.from,to:$0.to) })
                if kind == .pegSolitaire { XCTAssertEqual(initial.target,p.solution.firstIndex(of:1)) }
                if kind == .sowing { XCTAssertEqual(initial.path,Sowing.ring(p.size)) }
                if kind == .storehouseSowing { XCTAssertEqual(initial.path,StorehouseSowing.path(p.size)) }
                if kind == .towerOfHanoi { XCTAssertEqual(initial.target,TowerOfHanoi.target(p)) }
                if kind == .waterJugs { XCTAssertEqual(initial.goalAmounts,Array(p.solution.prefix(3))) } else { XCTAssertNil(initial.goalAmounts) }
                let json=String(decoding:try JSONEncoder().encode(generated),as:UTF8.self)
                XCTAssertFalse(json.contains("\"solution\""));XCTAssertFalse(json.contains("\"hint\""))
                func evaluate(_ moves:[W.Move])->W.Response{
                    W.execute(.init(family:family,operation:.evaluate,recipeVersion:family.recipeVersion,difficulty:band,seed:String(p.seed),moves:moves))
                }
                XCTAssertEqual(evaluate([]),generated)
                var state=p.startEntries,history:[W.Move]=[]
                while !BoardOutcome.isComplete(in:p,entries:state,mazeEdges:[],movesMade:history.count) {
                    XCTAssertLessThan(history.count,160)
                    let next=try XCTUnwrap(MoveRules.nextMove(in:p,entries:state,movesMade:history.count),"Actual legal witness unavailable")
                    history.append(.init(from:next.from,to:next.to))
                    state=try XCTUnwrap(MoveRules.result(of:next,in:p,entries:state))
                    let after=try XCTUnwrap(evaluate(history).moveBoard)
                    XCTAssertEqual(after.entries,state);XCTAssertEqual(after.movesMade,history.count)
                    XCTAssertEqual(after.solved,BoardOutcome.isComplete(in:p,entries:state,mazeEdges:[],movesMade:history.count))
                    if history.count==1 { XCTAssertEqual(evaluate([]).moveBoard,initial) }
                    if history.count>=160 { XCTFail("Bounded history exceeded");break }
                }
                let solved=try XCTUnwrap(evaluate(history).moveBoard)
                XCTAssertTrue(solved.solved);XCTAssertTrue(solved.legal.isEmpty);XCTAssertFalse(solved.stuck)
                XCTAssertEqual(evaluate(history+[.init(from:0,to:1)]).error,.invalidInput)
                XCTAssertEqual(evaluate([.init(from:-1,to:0)]).error,.invalidInput)
                XCTAssertEqual(evaluate([.init(from:0,to:64)]).error,.invalidInput)
                XCTAssertEqual(evaluate(Array(repeating:.init(from:0,to:1),count:161)).error,.invalidInput)
                if kind == .sowing || kind == .storehouseSowing {
                    let actual=try XCTUnwrap(initial.legal.first)
                    XCTAssertEqual(evaluate([.init(from:actual.from,to:(actual.from+1)%p.cellCount)]).error,.invalidInput)
                }
            }
        }
    }
}
