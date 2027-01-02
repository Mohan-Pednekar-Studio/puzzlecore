import XCTest
import Foundation
@testable import PuzzleMechanics

final class PictureJigsawPresentationTests: XCTestCase {
    private let unit=PictureJigsawGenerator.unitsPerCell
    private func place(_ p: PictureJigsawPiece, puzzle: PictureJigsawPuzzle) -> PictureJigsawPlacement {
        .init(pieceID:p.id,cell:p.imageOrigin.y/unit*puzzle.columns+p.imageOrigin.x/unit,quarterTurns:(4-p.initialQuarterTurns)%4)
    }
    private func apply(_ t: PictureJigsawImageTransform, _ p: PictureJigsawPoint) -> PictureJigsawPoint {
        .init(x:t.a*p.x+t.c*p.y+t.tx,y:t.b*p.x+t.d*p.y+t.ty)
    }
    private func turned(_ p: PictureJigsawPoint, _ turn: Int) -> PictureJigsawPoint {
        // Independent simple point rotation witness, not a second runtime rule.
        var value=p
        for _ in 0..<turn { value = .init(x:unit-value.y,y:value.x) }
        return value
    }
    func testEveryPieceRotationClipsMatchingSourcePixels() throws {
        for seed in [UInt64(0),1,42,UInt64.max] {
            let puzzle=try XCTUnwrap(PictureJigsawGenerator.generate(difficulty:.easy,seed:seed))
            let session=PictureJigsawSession(puzzle:puzzle)
            for p in puzzle.pieces {
                for extra in 0..<4 {
                    let scene=try XCTUnwrap(PictureJigsawPresentation.make(session:session,selection:.init(pieceID:p.id,quarterTurns:extra)))
                    let draw=try XCTUnwrap(scene.tray.first{ $0.pieceID==p.id })
                    let turn=(p.initialQuarterTurns+extra)%4
                    XCTAssertEqual(draw.rotation,turn)
                    XCTAssertNil(draw.cell)
                    XCTAssertTrue(scene.canRotate)
                    XCTAssertEqual(scene.tray.map(\.pieceID),puzzle.pieces.map(\.id))
                    XCTAssertTrue(scene.cells.allSatisfy{$0==nil})
                    let expected=p.outline.map { turned($0,turn) }
                    XCTAssertEqual(draw.clipOutline,expected)
                    XCTAssertEqual(draw.clipOutline,p.outline.map { apply(draw.sourceToScene,.init(x:p.imageOrigin.x+$0.x,y:p.imageOrigin.y+$0.y)) })
                    XCTAssertEqual(draw.sourceToScene.a*draw.sourceToScene.d-draw.sourceToScene.b*draw.sourceToScene.c,1)
                    XCTAssertEqual(draw.bounds.minX,expected.map(\.x).min())
                    XCTAssertEqual(draw.bounds.minY,expected.map(\.y).min())
                    XCTAssertEqual(draw.bounds.maxX,expected.map(\.x).max())
                    XCTAssertEqual(draw.bounds.maxY,expected.map(\.y).max())
                    var edges=p.edges
                    for _ in 0..<turn { edges.insert(edges.removeLast(),at:0) }
                    XCTAssertEqual(draw.screenEdges,edges)
                }
            }
            XCTAssertTrue(session.placements.isEmpty)
        }
    }
    func testPlacementDrawingAndUndoPreservePictureCoordinates() throws {
        for band in PictureJigsawGenerator.supportedDifficulties {
            let puzzle=try XCTUnwrap(PictureJigsawGenerator.generate(difficulty:band,seed:42))
            var session=PictureJigsawSession(puzzle:puzzle)
            let initial=try XCTUnwrap(PictureJigsawPresentation.make(session:session))
            XCTAssertEqual(initial.pictureWidth,puzzle.columns*unit)
            XCTAssertEqual(initial.pictureHeight,puzzle.rows*unit)
            XCTAssertFalse(initial.canRotate)
            for p in puzzle.pieces.reversed() {
                let action=place(p,puzzle:puzzle)
                XCTAssertTrue(session.place(action))
                let scene=try XCTUnwrap(PictureJigsawPresentation.make(session:session))
                let drawing=try XCTUnwrap(scene.placed.first{$0.pieceID==p.id})
                XCTAssertEqual(drawing.cell,action.cell)
                XCTAssertEqual(scene.cells[action.cell],p.id)
                XCTAssertFalse(scene.tray.contains{$0.pieceID==p.id})
                XCTAssertEqual(drawing.rotation,0)
                XCTAssertEqual(drawing.sourceToScene.a,1)
                XCTAssertEqual(drawing.sourceToScene.d,1)
                XCTAssertEqual(drawing.sourceToScene.tx,0)
                XCTAssertEqual(drawing.sourceToScene.ty,0)
                XCTAssertEqual(drawing.clipOutline,p.outline.map{.init(x:$0.x+p.imageOrigin.x,y:$0.y+p.imageOrigin.y)})
                XCTAssertNil(PictureJigsawPresentation.make(session:session,selection:.init(pieceID:p.id,quarterTurns:0)))
                if session.placements.count==1 {
                    XCTAssertTrue(session.undo())
                    XCTAssertEqual(PictureJigsawPresentation.make(session:session),initial)
                    XCTAssertTrue(session.place(action))
                }
            }
            XCTAssertTrue(session.solved)
            let done=try XCTUnwrap(PictureJigsawPresentation.make(session:session))
            XCTAssertTrue(done.solved)
            XCTAssertFalse(done.canUndo)
            XCTAssertTrue(done.tray.isEmpty)
            XCTAssertEqual(done.placed.map(\.cell),Array(0..<puzzle.pieces.count).map(Optional.some))
        }
    }
    func testPresentationWireIsStrictBoundedAndReadOnly() throws {
        let prefix="\"schemaVersion\":1,\"family\":\"pictureJigsaw\",\"recipeVersion\":1,\"difficulty\":\"easy\",\"seed\":\"42\""
        func call(_ body:String) -> Data { PictureJigsawWireV1.handle(Data(body.utf8)) }
        func decode(_ data:Data)throws->[String:Any]{try XCTUnwrap(JSONSerialization.jsonObject(with:data) as? [String:Any])}
        let generate="{"+prefix+",\"operation\":\"generate\"}"
        let root=call(generate)
        let request="{"+prefix+",\"operation\":\"presentation\",\"placements\":[],\"selection\":{\"pieceID\":0,\"quarterTurns\":2}}"
        let bytes=call(request)
        XCTAssertEqual(call(request),bytes)
        XCTAssertLessThan(bytes.count,65536)
        let obj=try decode(bytes)
        let scene=try XCTUnwrap(obj["presentation"] as? [String:Any])
        XCTAssertEqual(scene["pictureWidth"] as? Int,4000)
        XCTAssertEqual((scene["cells"] as? [Any])?.count,16)
        XCTAssertTrue((scene["cells"] as? [Any])?.allSatisfy{$0 is NSNull} == true)
        XCTAssertEqual(scene["canRotate"] as? Bool,true)
        let nilSelect=try decode(call("{"+prefix+",\"operation\":\"presentation\",\"placements\":[],\"selection\":null}"))
        XCTAssertNotNil(nilSelect["presentation"])
        for invalid in [request.replacingOccurrences(of:"\"quarterTurns\":2",with:"\"quarterTurns\":4"), request.replacingOccurrences(of:"\"pieceID\":0",with:"\"pieceID\":99"), request.replacingOccurrences(of:"\"pieceID\":0",with:"\"pieceID\":0,\"pieceID\":1"),request.replacingOccurrences(of:"\"easy\"",with:"\"beginner\"")] {
            XCTAssertNotNil(try decode(call(invalid))["error"])
        }
        XCTAssertEqual(call(generate),root)
        let puzzle=try XCTUnwrap(PictureJigsawGenerator.generate(difficulty:.easy,seed:42))
        let typed=try XCTUnwrap(PictureJigsawPresentation.make(session:.init(puzzle:puzzle),selection:.init(pieceID:0,quarterTurns:2)))
        let wireScene=try JSONDecoder().decode(PictureJigsawPresentation.self,from:JSONSerialization.data(withJSONObject:scene))
        XCTAssertEqual(wireScene,typed)
    }
}
