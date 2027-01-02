import Foundation
import XCTest
@testable import PuzzleMechanics

final class SpatialInputTests: XCTestCase {
    typealias W = PracticeWireV2

    func testActualMapWholeRegionAndGivenProtection() throws {
        for band in W.Family.mapColouring.supportedDifficulties {
            let made = W.execute(.init(family:.mapColouring,operation:.generate,recipeVersion:2,difficulty:band,seed:"12648430"))
            let seed=try XCTUnwrap(made.seed), board=try XCTUnwrap(made.spatial)
            let p=try XCTUnwrap(CalibratedPuzzleGenerator.replay(kind:.mapColouring,difficulty:band,seed:try XCTUnwrap(UInt64(seed))))
            let cell=try XCTUnwrap(board.givens.indices.first{board.givens[$0]==nil})
            let locked=try XCTUnwrap(board.givens.indices.first{board.givens[$0] != nil})
            func edit(_ entries:[Int?],_ command:[Int])->W.Response {
                W.execute(.init(family:.mapColouring,operation:.evaluate,recipeVersion:2,difficulty:band,seed:seed,entries:entries,inputs:command))
            }
            let placed=try XCTUnwrap(edit(board.givens,[cell,1]).spatial)
            let new=try XCTUnwrap(placed.editedEntries)
            XCTAssertEqual(new, SpatialInput.mapEdit(in:p,entries:board.givens,at:cell,colour:1))
            let layout=try XCTUnwrap(board.layout)
            for i in new.indices {
                XCTAssertEqual(new[i],layout[i]==layout[cell] ? 1 : board.givens[i])
            }
            XCTAssertEqual(edit(new,[cell,1]).error,.invalidInput)
            XCTAssertEqual(edit(new,[locked,2]).error,.invalidInput)
            XCTAssertEqual(edit(new,[cell,5]).error,.invalidInput)
            XCTAssertEqual(edit(new,[Int.max,1]).error,.invalidInput)
            XCTAssertEqual(edit(new,[cell,0]).spatial?.editedEntries,board.givens)
        }
    }

    func testActualShapeCommandsAndAnchorGeometry() throws {
        for band in W.Family.shapeFit.supportedDifficulties {
            let made = W.execute(.init(family:.shapeFit,operation:.generate,recipeVersion:2,difficulty:band,seed:"12648430"))
            let seed=try XCTUnwrap(made.seed), board=try XCTUnwrap(made.spatial)
            let p=try XCTUnwrap(CalibratedPuzzleGenerator.replay(kind:.shapeFit,difficulty:band,seed:try XCTUnwrap(UInt64(seed))))
            let options=try XCTUnwrap(board.pieceOrientations)
            XCTAssertEqual(options.count,p.shapePieces.count)
            XCTAssertTrue(SpatialInput.validShapeBoard(in:p,entries:board.givens))
            func action(_ entries:[Int?],_ command:[Int])->W.Response {
                W.execute(.init(family:.shapeFit,operation:.evaluate,recipeVersion:2,difficulty:band,seed:seed,entries:entries,inputs:command))
            }
            let shape = p.shapePieces[0]
            let orientation = try XCTUnwrap(SpatialInput.shapeOrientations(in:p,piece:1).firstIndex(of:shape))
            let actual=try XCTUnwrap(action(board.givens,[1,orientation,-1]).spatial)
            XCTAssertNil(actual.editedEntries)
            let anchors=try XCTUnwrap(actual.legalAnchors)
            XCTAssertEqual(anchors,SpatialInput.shapeAnchors(in:p,entries:board.givens,piece:1,shape:shape))
            let anchor=try XCTUnwrap(anchors.first)
            let placed=try XCTUnwrap(action(board.givens,[1,orientation,anchor]).spatial)
            let new=try XCTUnwrap(placed.editedEntries)
            XCTAssertEqual(new,SpatialInput.shapePlace(in:p,entries:board.givens,piece:1,shape:shape,anchor:anchor))
            XCTAssertEqual(new.filter{$0==1}.count,shape.count)
            XCTAssertTrue(SpatialInput.validShapeBoard(in:p,entries:new))
            XCTAssertEqual(action(new,[1,orientation,anchor]).error,.invalidInput)
            XCTAssertEqual(action(new,[Int.max,0,0]).error,.invalidInput)
            XCTAssertEqual(action(new,[1,Int.max,0]).error,.invalidInput)
            XCTAssertEqual(action(new,[1,orientation,Int.max]).error,.invalidInput)
            XCTAssertEqual(action(new,[1,-1,-1]).spatial?.editedEntries,board.givens)
            XCTAssertEqual(action(board.givens,[1,-1,-1]).error,.invalidInput)
            var partial=board.givens
            partial[try XCTUnwrap(partial.indices.first{partial[$0]==nil})]=1
            XCTAssertFalse(SpatialInput.validShapeBoard(in:p,entries:partial))
            XCTAssertEqual(action(partial,[1,orientation,-1]).error,.invalidInput)
            XCTAssertEqual(SpatialInput.rotate([GridPoint(Int.min,0)]),[])
            XCTAssertFalse(String(decoding:try JSONEncoder().encode(made),as:UTF8.self).contains("\"solution\""))
        }
    }
}
