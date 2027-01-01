import Foundation
import XCTest
@testable import PuzzleMechanics

final class PracticeWireV2LeapTests: XCTestCase {
    private typealias Wire = PracticeWireV2
    private func request(_ family: Wire.Family, _ level: Difficulty, _ operation: Wire.Operation = .generate,
                         moves: [Wire.Move]? = nil) -> Wire.Request {
        .init(family: family, operation: operation, recipeVersion: 1, difficulty: level,
              seed: "42", moves: moves)
    }
    private func response(_ request: Wire.Request) throws -> Wire.Response {
        let raw = Wire.handle(try JSONEncoder().encode(request))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: raw) as? [String: Any])
        if let leap = json["leap"] as? [String: Any] {
            XCTAssertEqual(Set(json.keys), ["schemaVersion","family","difficulty","recipeVersion","seed","leap"])
            XCTAssertTrue(Set(leap.keys).isSubset(of: ["coordinateScale","points","segments","rings","player","defender","legal","losingCount","remainingTurns","active","status"]))
            for move in try XCTUnwrap(leap["legal"] as? [[String: Any]]) { XCTAssertEqual(Set(move.keys), ["from","to"]) }
        }
        return try JSONDecoder().decode(Wire.Response.self, from: raw)
    }
    func testExactGeometryAndActualHopReplayForEveryFamilyAndBand() throws {
        let families: [(Wire.Family,LeapGame,Int)] = [(.pretwa,.pretwa,19),(.dashGuti,.dashGuti,21),(.terhuchu,.terhuchu,25)]
        for (family,game,count) in families {
            XCTAssertEqual(family.supportedDifficulties,[.beginner,.easy,.medium])
            for band in [Difficulty.beginner,.easy,.medium] {
                let p = try XCTUnwrap(LeapGenerator.replay(game: game,recipeVersion: 1,difficulty: band,seed: 42))
                var session = LeapSession(puzzle:p)
                let start = try response(request(family,band))
                let display = try XCTUnwrap(start.leap)
                XCTAssertEqual(display.points.count,count); XCTAssertEqual(display.coordinateScale,10000)
                XCTAssertEqual(display.segments,game.segments)
                XCTAssertEqual(display.points,game.points.map { [Int(($0.x*10000).rounded()),Int(($0.y*10000).rounded())] })
                XCTAssertEqual(display.rings,game.rings.map { Int(($0*10000).rounded()) })
                XCTAssertEqual(display.losingCount,game.losingCount)
                XCTAssertEqual(try response(request(family,band,.evaluate,moves:[])),start)
                var moves = [Wire.Move]()
                while let next = session.hint {
                    XCTAssertNotNil(session.play(from:next.from,to:next.to))
                    moves.append(.init(from:next.from,to:next.to))
                    XCTAssertLessThanOrEqual(moves.count,27)
                    let result = try XCTUnwrap(response(request(family,band,.evaluate,moves:moves)).leap)
                    XCTAssertEqual(result.player,session.player);XCTAssertEqual(result.defender,session.defender)
                    XCTAssertEqual(result.active,session.active);XCTAssertEqual(result.remainingTurns,session.remaining)
                    XCTAssertEqual(result.legal,session.legal.map { .init(from:$0.from,to:$0.to) })
                    XCTAssertEqual(result.status,session.status.rawValue)
                }
                XCTAssertEqual(session.status,.won)
                XCTAssertEqual(Wire.execute(request(family,band,.evaluate,moves:moves+[.init(from:0,to:1)])).error,.invalidInput)
            }
        }
    }
    func testUnknownNestedKeysAndOldFamiliesFailClosed() {
        XCTAssertEqual(Wire.execute(request(.pretwa,.beginner,.evaluate,moves:[.init(from:-1,to:0)])).error,.invalidInput)
        XCTAssertEqual(Wire.execute(request(.pretwa,.beginner,.evaluate,moves:Array(repeating:.init(from:0,to:1),count:28))).error,.invalidInput)
        let raw = Data(#"{"schemaVersion":2,"family":"pretwa","operation":"evaluate","recipeVersion":1,"difficulty":"beginner","seed":"42","moves":[{"from":0,"to":1,"solution":true}]}"#.utf8)
        XCTAssertEqual(String(decoding:Wire.handle(raw),as:UTF8.self),#"{"error":"invalidRequest","schemaVersion":2}"#)
        let old = Data(#"{"schemaVersion":2,"family":"magicSquare","operation":"generate","recipeVersion":2,"difficulty":"beginner","seed":"42","moves":null}"#.utf8)
        XCTAssertEqual(String(decoding:Wire.handle(old),as:UTF8.self),#"{"error":"invalidRequest","schemaVersion":2}"#)
    }
}
