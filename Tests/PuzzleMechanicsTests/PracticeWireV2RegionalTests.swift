import Foundation
import XCTest
@testable import PuzzleMechanics

final class PracticeWireV2RegionalTests: XCTestCase {
    private typealias Wire = PracticeWireV2
    private func request(_ family: Wire.Family,_ band: Difficulty,_ seed: UInt64,
                         _ op: Wire.Operation = .generate,inputs:[Int]? = nil,moves:[Wire.Move]? = nil) -> Wire.Request {
        .init(family:family,operation:op,recipeVersion:1,difficulty:band,seed:String(seed),inputs:inputs,moves:moves)
    }
    private func response(_ request:Wire.Request,_ payload:String) throws -> Wire.Response {
        let bytes=Wire.handle(try JSONEncoder().encode(request))
        let object=try XCTUnwrap(JSONSerialization.jsonObject(with:bytes) as? [String:Any])
        XCTAssertEqual(Set(object.keys),["schemaVersion","family","recipeVersion","difficulty","seed",payload])
        let body=try XCTUnwrap(object[payload] as? [String:Any])
        XCTAssertFalse(body.keys.contains("hint"));XCTAssertFalse(body.keys.contains("solution"))
        return try JSONDecoder().decode(Wire.Response.self,from:bytes)
    }
    func testTigerTrapActualVisiblePilesLegalHopsAndTerminalReplay() throws {
        XCTAssertEqual(Wire.Family.tigerTrap.supportedDifficulties,[.beginner,.easy])
        for band in TigerTrapGenerator.supportedDifficulties {
            let puzzle=try XCTUnwrap(TigerTrapGenerator.replay(recipeVersion:1,difficulty:band,seed:42))
            var session=TigerTrapSession(puzzle:puzzle)
            let start=try response(request(.tigerTrap,band,42),"tiger")
            let board=try XCTUnwrap(start.tiger)
            XCTAssertEqual(board.points.count,25);XCTAssertEqual(board.segments,TigerTrapGenerator.segments)
            XCTAssertEqual(board.goats,session.goats);XCTAssertEqual(board.tigers,session.tigers)
            XCTAssertEqual(try response(request(.tigerTrap,band,42,.evaluate,moves:[]),"tiger"),start)
            var moves=[Wire.Move]()
            while let move=session.hint {
                XCTAssertNotNil(session.play(from:move.from,to:move.to))
                moves.append(.init(from:move.from,to:move.to))
                let actual=try XCTUnwrap(response(request(.tigerTrap,band,42,.evaluate,moves:moves),"tiger").tiger)
                XCTAssertEqual(actual.goats,session.goats);XCTAssertEqual(actual.tigers,session.tigers)
                XCTAssertEqual(actual.legal,session.legal.map { .init(from:$0.from,to:$0.to) })
                XCTAssertEqual(actual.remainingTurns,session.remaining);XCTAssertEqual(actual.status,session.status.rawValue)
            }
            XCTAssertEqual(session.status,.won)
        }
        XCTAssertEqual(Wire.execute(request(.tigerTrap,.medium,42)).error,.unsupportedDifficulty)
        XCTAssertEqual(Wire.execute(request(.tigerTrap,.beginner,42,.evaluate,moves:[.init(from:-1,to:0)])).error,.invalidInput)
    }
    func testSeedCaptureActualPitsAndTerminalReplay() throws {
        XCTAssertEqual(Wire.Family.seedCapture.supportedDifficulties,[.beginner,.easy,.medium])
        for band in SeedCaptureGenerator.supportedDifficulties {
            let puzzle=try XCTUnwrap(SeedCaptureGenerator.replay(recipeVersion:1,difficulty:band,seed:1))
            var session=SeedCaptureSession(puzzle:puzzle)
            let start=try response(request(.seedCapture,band,1),"seedCapture")
            XCTAssertEqual(start.seedCapture?.seeds,puzzle.seeds);XCTAssertEqual(start.seedCapture?.target,puzzle.target)
            XCTAssertEqual(try response(request(.seedCapture,band,1,.evaluate,inputs:[]),"seedCapture"),start)
            var inputs=[Int]()
            while let pit=session.hint,session.status == .playing {
                XCTAssertNotNil(session.play(pit:pit));inputs.append(pit)
                let actual=try XCTUnwrap(response(request(.seedCapture,band,1,.evaluate,inputs:inputs),"seedCapture").seedCapture)
                XCTAssertEqual(actual.seeds,session.seeds);XCTAssertEqual(actual.taken,session.taken)
                XCTAssertEqual(actual.legalPits,session.legal);XCTAssertEqual(actual.status,session.status.rawValue)
                XCTAssertEqual(actual.remainingTurns,session.remaining)
            }
            XCTAssertEqual(session.status,.won)
        }
        XCTAssertEqual(Wire.execute(request(.seedCapture,.beginner,1,.evaluate,inputs:[6])).error,.invalidInput)
    }
    func testRingMazeRealGeometryAndCanonicalPathNotHint() throws {
        XCTAssertEqual(Wire.Family.ringMaze.supportedDifficulties,[.beginner])
        let puzzle=try XCTUnwrap(RingMazeGenerator.generate(difficulty:.beginner,seed:1))
        var session=RingMazeSession(puzzle:puzzle)
        let start=try response(request(.ringMaze,.beginner,1),"maze")
        let board=try XCTUnwrap(start.maze)
        XCTAssertEqual(board.open,puzzle.open);XCTAssertEqual(board.path,[board.entrance]);XCTAssertEqual(board.rings,5)
        XCTAssertEqual(board.sectors,12);XCTAssertEqual(board.centre,60)
        XCTAssertEqual(try response(request(.ringMaze,.beginner,1,.evaluate,inputs:[]),"maze"),start)
        while let next=session.hint {
            XCTAssertTrue(session.move(to:next))
            let actual=try XCTUnwrap(response(request(.ringMaze,.beginner,1,.evaluate,inputs:Array(session.path.dropFirst())),"maze").maze)
            XCTAssertEqual(actual.path,session.path);XCTAssertEqual(actual.legal,session.legal);XCTAssertEqual(actual.solved,session.solved)
        }
        XCTAssertTrue(session.solved)
        XCTAssertEqual(Wire.execute(request(.ringMaze,.beginner,1,.evaluate,inputs:[0])).error,.invalidInput)
        XCTAssertEqual(Wire.execute(request(.ringMaze,.beginner,1,.evaluate,inputs:[1,1])).error,.invalidInput)
        XCTAssertEqual(Wire.execute(request(.ringMaze,.easy,1)).error,.unsupportedDifficulty)
    }
}
