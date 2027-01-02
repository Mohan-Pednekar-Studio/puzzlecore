import Foundation
import XCTest
@testable import PuzzleMechanics

final class SpatialPracticeWireTests:XCTestCase {
    func testActualAllSpatialBandsAndCanonicalReplay() throws {
        typealias W = PracticeWireV2
        let cases:[(W.Family,PuzzleKind)] = [(.mapColouring,.mapColouring),(.shapeFit,.shapeFit),(.maze,.maze)]
        for (family,kind) in cases {
            XCTAssertEqual(family.supportedDifficulties,CalibratedPuzzleGenerator.availableDifficulties(for:kind))
            for band in family.supportedDifficulties {
                let made = W.execute(.init(family:family,operation:.generate,recipeVersion:2,difficulty:band,seed:"12648430"))
                let show = try XCTUnwrap(made.spatial,"\(family)/\(band)")
                let id = try XCTUnwrap(made.seed)
                let p = try XCTUnwrap(CalibratedPuzzleGenerator.replay(kind:kind,difficulty:band,seed:try XCTUnwrap(UInt64(id))))
                func eval(_ entries:[Int?]?=nil,_ inputs:[Int]?=nil)->W.Response {
                    W.execute(.init(family:family,operation:.evaluate,recipeVersion:2,difficulty:band,seed:id,entries:entries,inputs:inputs))
                }
                XCTAssertEqual(show.givens,p.givens)
                XCTAssertEqual(show.layout,p.layout)
                XCTAssertFalse(show.solved)
                if kind == .maze {
                    XCTAssertNil(show.pieces)
                    XCTAssertEqual(show.openings,Maze.openings(n:p.size,layout:try XCTUnwrap(p.layout)))
                    XCTAssertEqual(eval(nil,[]),made)
                    let solution = MazePath.solution(in:p)
                    let flat = zip(solution,solution.dropFirst()).flatMap { [$0,$1] }
                    XCTAssertTrue(try XCTUnwrap(eval(nil,flat).spatial).solved)
                    XCTAssertEqual(eval(nil,[0,0]).error,.invalidInput)
                    XCTAssertEqual(eval(nil,[0]).error,.invalidInput)
                    XCTAssertEqual(eval(nil,flat+Array(flat.prefix(2))).error,.invalidInput)
                    XCTAssertEqual(eval(p.givens,[]).error,.invalidInput)
                    let allOpen = (0..<p.cellCount).flatMap { a in
                        MazePath.neighbors(of:a,in:p).filter { $0>a }.flatMap { [a,$0] }
                    }
                    XCTAssertEqual(allOpen.count,2*(p.cellCount-1))
                    XCTAssertNotNil(eval(nil,allOpen).spatial)
                } else {
                    XCTAssertEqual(eval(p.startEntries),made)
                    let solved = try XCTUnwrap(eval(p.solution.map(Optional.some)).spatial)
                    XCTAssertTrue(solved.solved)
                    XCTAssertEqual(eval(p.startEntries,[]).error,.invalidInput)
                    XCTAssertEqual(eval([]).error,.invalidInput)
                    if kind == .shapeFit {
                        XCTAssertEqual(show.pieces,ShapeFit.pieces(of:p.solution,n:p.size).map(ShapeFit.canonical).map { $0.map { [$0.row,$0.column] } })
                        XCTAssertEqual(solved.completedPieces,Array(0..<p.symbols.count))
                    } else {
                        XCTAssertNil(show.pieces)
                    }
                }
                let payload = try JSONEncoder().encode(made)
                XCTAssertFalse(String(decoding:payload,as:UTF8.self).contains("\"solution\""))
                print("SPATIAL \(family)/\(band) seed=\(id) size=\(p.size)")
            }
        }
    }
}
