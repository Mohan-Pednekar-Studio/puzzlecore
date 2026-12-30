import XCTest
@testable import PuzzleMechanics

final class PracticeWireTests:XCTestCase {
    typealias Req=PracticeWire.Request
    private func request(_ family:PracticeWire.Family,_ operation:PracticeWire.Operation,_ difficulty:Difficulty,
                         entries:[Int?]?=nil,links:[Bool?]?=nil,moves:[PracticeWire.Move]?=nil)->Req{
        .init(family:family,operation:operation,difficulty:difficulty,seed:"42",entries:entries,links:links,moves:moves)
    }
    func testSquareAndLoopMatchActualMechanics()throws {
        for level in [Difficulty.beginner,.easy] {
            let p=try XCTUnwrap(PandiagonalPracticeGenerator.generate(difficulty:level,seed:42))
            let square=try XCTUnwrap(PracticeWire.execute(request(.pandiagonal,.generate,level)).square)
            XCTAssertEqual(square.givens,p.givens)
            XCTAssertFalse(square.solved)
            let solved=try XCTUnwrap(PracticeWire.execute(request(.pandiagonal,.evaluate,level,entries:p.solution.map(Optional.some))).square)
            XCTAssertTrue(solved.solved);XCTAssertTrue(solved.conflicts.isEmpty)
            var altered=p.givens;altered[try XCTUnwrap(p.givens.firstIndex{$0 != nil})]=nil
            XCTAssertEqual(PracticeWire.execute(request(.pandiagonal,.evaluate,level,entries:altered)).error,.invalidInput)
            let proof:LoopTree.ProofClass=level == .beginner ? .degree:.connectivity
            let internalPuzzle=try XCTUnwrap(LoopTree.generate(seed:42,proof:proof))
            let lp=try XCTUnwrap(LoopPracticeGenerator.generate(difficulty:level,seed:42))
            let board=try XCTUnwrap(PracticeWire.execute(request(.loopTree,.generate,level)).loop)
            XCTAssertEqual(board.fixed,lp.fixed);XCTAssertEqual(board.clues,lp.clues)
            XCTAssertFalse(board.solved);XCTAssertNil(board.boundary)
            let links:[Bool?]=internalPuzzle.solution.map{$0==1}
            let completed=try XCTUnwrap(PracticeWire.execute(request(.loopTree,.evaluate,level,links:links)).loop)
            XCTAssertTrue(completed.solved)
            XCTAssertEqual(completed.boundary?.map{[$0.x,$0.y]},lp.boundary(links)?.map{[$0.x,$0.y]})
        }
    }
    func testHuntReplaysOnlyLegalMoves()throws {
        for level in [Difficulty.beginner,.easy] {
            let initial=try XCTUnwrap(HuntPracticeGenerator.generate(difficulty:level,seed:42))
            let s=HuntPracticeSession(puzzle:initial)
            let actual=try XCTUnwrap(PracticeWire.execute(request(.huntGraph,.generate,level)).hunt)
            XCTAssertEqual(actual.hunters,s.board.hunters)
            XCTAssertEqual(actual.herd,s.board.herd)
            XCTAssertEqual(actual.legalMoves,s.legalMoves.compactMap{m in m.from.map{.init(from:$0,to:m.to)}})
            let move=try XCTUnwrap(actual.legalMoves.first)
            var expected=s
            XCTAssertNotNil(expected.play(from:move.from,to:move.to))
            let settled=try XCTUnwrap(PracticeWire.execute(request(.huntGraph,.evaluate,level,moves:[move])).hunt)
            XCTAssertEqual(settled.hunters,expected.board.hunters)
            XCTAssertEqual(settled.herd,expected.board.herd)
            XCTAssertEqual(settled.status,expected.status.rawValue)
            XCTAssertEqual(settled.remainingTurns,expected.remainingHunterTurns)
            XCTAssertEqual(PracticeWire.execute(request(.huntGraph,.evaluate,level,moves:[.init(from:-1,to:999)])).error,.invalidInput)
        }
    }
    func testBoundedCanonicalJSONAndNoMixedPayload()throws{
        let maxSeed=Req(family:.huntGraph,operation:.generate,difficulty:.beginner,seed:"18446744073709551615")
        let input=try JSONEncoder().encode(maxSeed)
        let data=PracticeWire.handle(input)
        XCTAssertEqual(data,PracticeWire.handle(input))
        let response=try JSONDecoder().decode(PracticeWire.Response.self,from:data)
        XCTAssertEqual(response.seed,maxSeed.seed)
        XCTAssertNotNil(response.hunt);XCTAssertNil(response.square);XCTAssertNil(response.loop)
        XCTAssertEqual(PracticeWire.execute(.init(family:.huntGraph,operation:.generate,difficulty:.beginner,seed:"042")).error,.invalidSeed)
        XCTAssertEqual(PracticeWire.execute(.init(family:.loopTree,operation:.generate,difficulty:.hard,seed:"42")).error,.unsupportedDifficulty)
        XCTAssertEqual(PracticeWire.execute(.init(family:.pandiagonal,operation:.generate,recipeVersion:0,difficulty:.easy,seed:"42")).error,.unsupportedRecipe)
        XCTAssertEqual(PracticeWire.execute(request(.loopTree,.generate,.beginner,entries:[1])).error,.invalidInput)
        XCTAssertEqual(PracticeWire.execute(request(.pandiagonal,.evaluate,.beginner,entries:[1])).error,.invalidInput)
        let oversized=try JSONDecoder().decode(PracticeWire.Response.self,from:PracticeWire.handle(Data(repeating:0,count:4097)))
        XCTAssertEqual(oversized.error,.requestTooLarge)
        let malformed=try JSONDecoder().decode(PracticeWire.Response.self,from:PracticeWire.handle(Data([0xff])))
        XCTAssertEqual(malformed.error,.invalidRequest)
    }
}
