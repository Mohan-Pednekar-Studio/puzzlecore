import Foundation
import XCTest
@testable import PuzzleMechanics

final class ExtendedRegionalWireTests:XCTestCase {
    typealias W = PracticeWireV2
    func testPandiagonalAllFourBandsUseSameActualV1EngineWithoutChangingV1Admission() throws {
        for band in PandiagonalPracticeGenerator.supportedDifficulties {
            let p = try XCTUnwrap((UInt64(1)...64).lazy.compactMap { PandiagonalPracticeGenerator.replay(recipeVersion:1,difficulty:band,seed:$0) }.first)
            let r = W.execute(.init(family:.pandiagonal,operation:.generate,recipeVersion:1,difficulty:band,seed:String(p.seed)))
            XCTAssertEqual(r.square?.givens,p.givens)
            let replay = W.execute(.init(family:.pandiagonal,operation:.evaluate,recipeVersion:1,difficulty:band,seed:String(p.seed),entries:p.givens))
            XCTAssertEqual(replay,r)
            let v1 = PracticeWire.execute(.init(family:.pandiagonal,operation:.generate,difficulty:band,seed:String(p.seed)))
            if band <= .easy { XCTAssertEqual(v1.square,r.square) }
            else { XCTAssertEqual(v1.error,.unsupportedDifficulty) }
            XCTAssertEqual(W.execute(.init(family:.pandiagonal,operation:.evaluate,recipeVersion:1,difficulty:band,seed:String(p.seed),entries:[])).error,.invalidInput)
        }
    }
    func testThreeTurnTacticalRoutesUseRealSessionsAndRejectFourthTurn() throws {
        let band = Difficulty.medium
        let hunt = try XCTUnwrap(HuntPracticeGenerator.generate(difficulty:band,seed:1))
        let initial = HuntPracticeSession(puzzle:hunt)
        func pathHunt(_ session:HuntPracticeSession,_ moves:[W.Move]=[])->[W.Move]? {
            for move in session.legalMoves {
                guard let from=move.from else { continue }
                var next=session
                guard let turn=next.play(from:from,to:move.to) else { continue }
                let path=moves+[W.Move(from:from,to:move.to)]
                if turn.status == .won { return path }
                if turn.status == .playing, let win=pathHunt(next,path) {return win}
            }
            return nil
        }
        let win=try XCTUnwrap(pathHunt(initial))
        XCTAssertEqual(win.count,3)
        let response=W.execute(.init(family:.huntGraph,operation:.evaluate,recipeVersion:1,difficulty:band,seed:String(hunt.seed),moves:win))
        XCTAssertEqual(response.hunt?.status,"won")
        XCTAssertEqual(W.execute(.init(family:.huntGraph,operation:.evaluate,recipeVersion:1,difficulty:band,seed:String(hunt.seed),moves:win+Array(win.prefix(1)))).error,.invalidInput)
        XCTAssertEqual(PracticeWire.execute(.init(family:.huntGraph,operation:.generate,difficulty:band,seed:String(hunt.seed))).error,.unsupportedDifficulty)
        let r=try XCTUnwrap(RelaySowingPracticeGenerator.generate(difficulty:band,seed:1))
        let m=try XCTUnwrap(MillPlacementGenerator.generate(difficulty:band,seed:1))
        func pathRelay(_ session:RelaySowingPracticeSession,_ moves:[Int]=[])->[Int]? {
            for pit in session.legalPits {
                var next=session;guard let turn=next.play(pit:pit) else {continue}
                let path=moves+[pit];if turn.status == .won{return path}
                if turn.status == .playing,let win=pathRelay(next,path){return win}
            };return nil
        }
        func pathMill(_ session:MillPlacementSession,_ moves:[Int]=[])->[Int]? {
            for point in session.legal {
                var next=session;guard let turn=next.play(point:point) else {continue}
                let path=moves+[point];if turn.status == .won{return path}
                if turn.status == .playing,let win=pathMill(next,path){return win}
            };return nil
        }
        let relay=try XCTUnwrap(pathRelay(.init(puzzle:r))), mill=try XCTUnwrap(pathMill(.init(puzzle:m)))
        for (family,seed,path) in [(W.Family.relaySowing,r.seed,relay),(.millPlacement,m.seed,mill)] {
            XCTAssertEqual(path.count,3)
            let result=W.execute(.init(family:family,operation:.evaluate,recipeVersion:1,difficulty:band,seed:String(seed),inputs:path))
            XCTAssertEqual(result.relay?.status ?? result.mill?.status,"won")
            XCTAssertEqual(W.execute(.init(family:family,operation:.evaluate,recipeVersion:1,difficulty:band,seed:String(seed),inputs:path+Array(path.prefix(1)))).error,.invalidInput)
        }
    }
}
