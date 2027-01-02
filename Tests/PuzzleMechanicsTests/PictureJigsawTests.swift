import XCTest
import Foundation
@testable import PuzzleMechanics

final class PictureJigsawTests: XCTestCase {
    private let unit = PictureJigsawGenerator.unitsPerCell

    private func correct(_ piece: PictureJigsawPiece, _ puzzle: PictureJigsawPuzzle) -> PictureJigsawPlacement {
        .init(pieceID: piece.id,
              cell: piece.imageOrigin.y / unit * puzzle.columns + piece.imageOrigin.x / unit,
              quarterTurns: (4 - piece.initialQuarterTurns) % 4)
    }

    private func area2(_ points: [PictureJigsawPoint]) -> Int64 {
        points.indices.reduce(0) { sum, i in
            let a = points[i], b = points[(i+1) % points.count]
            return sum + Int64(a.x) * Int64(b.y) - Int64(b.x) * Int64(a.y)
        }
    }

    private func orientation(_ a: PictureJigsawPoint, _ b: PictureJigsawPoint, _ c: PictureJigsawPoint) -> Int64 {
        Int64(b.x-a.x) * Int64(c.y-a.y) - Int64(b.y-a.y) * Int64(c.x-a.x)
    }

    private func intersects(_ a: PictureJigsawPoint, _ b: PictureJigsawPoint,
                            _ c: PictureJigsawPoint, _ d: PictureJigsawPoint) -> Bool {
        func on(_ a: PictureJigsawPoint, _ b: PictureJigsawPoint, _ x: PictureJigsawPoint) -> Bool {
            min(a.x,b.x) <= x.x && x.x <= max(a.x,b.x) &&
            min(a.y,b.y) <= x.y && x.y <= max(a.y,b.y)
        }
        let p=orientation(a,b,c), q=orientation(a,b,d), r=orientation(c,d,a), s=orientation(c,d,b)
        if p == 0 && on(a,b,c) || q == 0 && on(a,b,d) || r == 0 && on(c,d,a) || s == 0 && on(c,d,b) {
            return true
        }
        return (p > 0) != (q > 0) && (r > 0) != (s > 0)
    }

    func testCutsAreSimpleComplementaryAndTileTheEntirePicture() throws {
        XCTAssertEqual(PictureJigsawGenerator.supportedDifficulties, [.beginner,.easy])
        for difficulty in PictureJigsawGenerator.supportedDifficulties {
            for seed in Array(0..<64).map(UInt64.init) + [UInt64.max] {
                let puzzle = try XCTUnwrap(PictureJigsawGenerator.generate(difficulty: difficulty, seed: seed))
                XCTAssertEqual(PictureJigsawGenerator.replay(recipeVersion: 1, difficulty: difficulty, seed: seed), puzzle)
                let count = puzzle.rows * puzzle.columns
                XCTAssertEqual(count, difficulty == .beginner ? 9 : 16)
                XCTAssertEqual(puzzle.pieces.map(\.id), Array(0..<count))
                let byCell = Dictionary(uniqueKeysWithValues: puzzle.pieces.map { (correct($0,puzzle).cell, $0) })
                XCTAssertEqual(Set(byCell.keys), Set(0..<count))
                XCTAssertNotEqual(puzzle.pieces.map { correct($0,puzzle).cell }, Array(0..<count))
                if difficulty == .beginner {
                    XCTAssertFalse(puzzle.allowsRotation)
                    XCTAssertTrue(puzzle.pieces.allSatisfy { $0.initialQuarterTurns == 0 })
                } else {
                    XCTAssertTrue(puzzle.allowsRotation)
                    XCTAssertTrue(puzzle.pieces.contains { $0.initialQuarterTurns != 0 })
                }
                var total: Int64 = 0
                for cell in 0..<count {
                    let row = cell/puzzle.columns, col = cell%puzzle.columns
                    let piece = try XCTUnwrap(byCell[cell])
                    XCTAssertEqual(piece.edges.count,4)
                    XCTAssertTrue(piece.edges.allSatisfy { (-3...3).contains($0) })
                    XCTAssertEqual(piece.edges[0] == 0,row == 0)
                    XCTAssertEqual(piece.edges[1] == 0,col == puzzle.columns-1)
                    XCTAssertEqual(piece.edges[2] == 0,row == puzzle.rows-1)
                    XCTAssertEqual(piece.edges[3] == 0,col == 0)
                    if col+1 < puzzle.columns {
                        let other = try XCTUnwrap(byCell[cell+1])
                        XCTAssertEqual(piece.edges[1], -other.edges[3])
                        let right = PictureJigsawGenerator.edgeContour(piece.edges[1]).map {
                            PictureJigsawPoint(x:unit+$0.y,y:$0.x)
                        }
                        let left = PictureJigsawGenerator.edgeContour(other.edges[3]).reversed().map {
                            PictureJigsawPoint(x:unit-$0.y,y:unit-$0.x)
                        }
                        XCTAssertEqual(right,left)
                    }
                    if row+1 < puzzle.rows {
                        let other = try XCTUnwrap(byCell[cell+puzzle.columns])
                        XCTAssertEqual(piece.edges[2],-other.edges[0])
                        let bottom = PictureJigsawGenerator.edgeContour(piece.edges[2]).map {
                            PictureJigsawPoint(x:unit-$0.x,y:unit+$0.y)
                        }
                        let top = PictureJigsawGenerator.edgeContour(other.edges[0]).reversed().map {
                            PictureJigsawPoint(x:$0.x,y:unit-$0.y)
                        }
                        XCTAssertEqual(bottom,top)
                    }
                    let points=piece.outline
                    XCTAssertTrue((4...48).contains(points.count))
                    XCTAssertTrue(points.allSatisfy {
                        (0...puzzle.columns*unit).contains(piece.imageOrigin.x+$0.x)
                        && (0...puzzle.rows*unit).contains(piece.imageOrigin.y+$0.y)
                    })
                    XCTAssertGreaterThan(area2(points),0)
                    total += area2(points)
                    // Nonadjacent polygon segments must not intersect.
                    for i in points.indices {
                        for j in (i+1)..<points.count where j != i+1 && !(i==0 && j==points.count-1) {
                            XCTAssertFalse(intersects(points[i],points[(i+1)%points.count],
                                                      points[j],points[(j+1)%points.count]))
                        }
                    }
                }
                XCTAssertEqual(total, 2*Int64(count)*Int64(unit)*Int64(unit))
            }
        }
        XCTAssertNil(PictureJigsawGenerator.generate(difficulty: .medium, seed: 0))
        XCTAssertNil(PictureJigsawGenerator.replay(recipeVersion: 2, difficulty: .beginner, seed: 0))
    }

    func testPlacementReplayUndoAndTerminalState() throws {
        for level in PictureJigsawGenerator.supportedLevels {
            let puzzle = try XCTUnwrap(PictureJigsawGenerator.generate(difficulty: level.difficulty, seed: 42))
            var game=PictureJigsawSession(puzzle:puzzle)
            let first=correct(puzzle.pieces[0],puzzle)
            let initial=game
            XCTAssertFalse(game.undo())
            for bad in [
                PictureJigsawPlacement(pieceID:-1,cell:first.cell,quarterTurns:first.quarterTurns),
                .init(pieceID:Int.max,cell:first.cell,quarterTurns:0),
                .init(pieceID:first.pieceID,cell:-1,quarterTurns:first.quarterTurns),
                .init(pieceID:first.pieceID,cell:Int.max,quarterTurns:0),
                .init(pieceID:first.pieceID,cell:(first.cell+1)%puzzle.pieces.count,quarterTurns:first.quarterTurns),
                .init(pieceID:first.pieceID,cell:first.cell,quarterTurns:(first.quarterTurns+1)%4),
                .init(pieceID:first.pieceID,cell:first.cell,quarterTurns:4)
            ] {
                XCTAssertFalse(game.place(bad))
                XCTAssertEqual(game,initial)
                XCTAssertNil(PictureJigsawSession.restore(puzzle:puzzle,placements:[bad]))
            }
            XCTAssertTrue(game.place(first))
            let committed=game
            XCTAssertFalse(game.place(first))
            XCTAssertEqual(game,committed)
            XCTAssertNil(PictureJigsawSession.restore(puzzle:puzzle,placements:[first,first]))
            XCTAssertTrue(game.canUndo)
            XCTAssertTrue(game.undo())
            XCTAssertEqual(game,initial)
            for piece in puzzle.pieces.reversed() {
                XCTAssertTrue(game.place(correct(piece,puzzle)))
            }
            XCTAssertTrue(game.solved)
            XCTAssertFalse(game.canUndo)
            XCTAssertFalse(game.undo())
            XCTAssertEqual(PictureJigsawSession.restore(puzzle:puzzle,placements:game.placements),game)
            XCTAssertFalse(game.place(first))
            XCTAssertNil(PictureJigsawSession.restore(puzzle:puzzle,placements:game.placements+[first]))
        }
    }

    private func decode(_ data:Data) throws -> [String:Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with:data) as? [String:Any])
    }
    private func run(_ text:String) throws -> [String:Any] {
        try decode(PictureJigsawWireV1.handle(Data(text.utf8)))
    }

    func testImmutableRecipeOneWireAnchors() {
        // Observed from the actual release-build C ABI when recipe 1 was
        // introduced. Preserve both the shape/tray ordering and wire bytes.
        let anchors: [(String,String,Int,UInt64)] = [
            ("beginner","0",6452,0xaf5061bb6e1b95c8),
            ("easy","18446744073709551615",12423,0x924112ef6c967c84)
        ]
        for (band,seed,count,expected) in anchors {
            let request = "{\"schemaVersion\":1,\"family\":\"pictureJigsaw\",\"operation\":\"generate\",\"recipeVersion\":1,\"difficulty\":\"\(band)\",\"seed\":\"\(seed)\"}"
            let bytes = PictureJigsawWireV1.handle(Data(request.utf8))
            let fingerprint = bytes.reduce(UInt64(14695981039346656037)) { ($0 ^ UInt64($1)) &* 1099511628211 }
            XCTAssertEqual(bytes.count,count)
            XCTAssertEqual(fingerprint,expected)
        }
    }

    func testWireUsesExactBoundedInputOnlyContract() throws {
        let prefix = "\"schemaVersion\":1,\"family\":\"pictureJigsaw\""
        let id = prefix+",\"recipeVersion\":1,\"difficulty\":\"easy\",\"seed\":\"18446744073709551615\""
        let request = "{"+id+",\"operation\":\"generate\"}"
        let original = PictureJigsawWireV1.handle(Data(request.utf8))
        XCTAssertLessThan(original.count,65536)
        XCTAssertEqual(original,PictureJigsawWireV1.handle(Data(request.utf8)))
        let generated = try decode(original)
        XCTAssertEqual(generated["seed"] as? String,"18446744073709551615")
        XCTAssertEqual(generated["rows"] as? Int,4)
        XCTAssertEqual(generated["columns"] as? Int,4)
        XCTAssertEqual(generated["unitsPerCell"] as? Int,1000)
        XCTAssertEqual((generated["pieces"] as? [Any])?.count,16)
        XCTAssertFalse(String(decoding:original,as:UTF8.self).contains("\"solution\""))
        XCTAssertFalse(String(decoding:original,as:UTF8.self).contains("placementsByPiece"))
        XCTAssertEqual(try run("{"+prefix+",\"operation\":\"capabilities\"}")["recipeVersion"] as? Int,1)
        let puzzle=try XCTUnwrap(PictureJigsawGenerator.generate(difficulty:.easy,seed:UInt64.max))
        let first=correct(puzzle.pieces[0],puzzle)
        let encoded=String(decoding:try JSONEncoder().encode(first),as:UTF8.self)
        let placed=try run("{"+id+",\"operation\":\"place\",\"placements\":[],\"placement\":"+encoded+"}")
        XCTAssertEqual((placed["placements"] as? [Any])?.count,1)
        let reopen=try run("{"+id+",\"operation\":\"open\",\"placements\":["+encoded+"]}")
        XCTAssertEqual(NSDictionary(dictionary:placed),NSDictionary(dictionary:reopen))
        let undone=try run("{"+id+",\"operation\":\"undo\",\"placements\":["+encoded+"]}")
        XCTAssertEqual(NSDictionary(dictionary:undone),NSDictionary(dictionary:generated))
        let restarted=try run("{"+id+",\"operation\":\"restart\",\"placements\":["+encoded+"]}")
        XCTAssertEqual(NSDictionary(dictionary:restarted),NSDictionary(dictionary:generated))
        XCTAssertEqual(try run("{"+id+",\"operation\":\"open\",\"placements\":["+encoded+","+encoded+"]}")["error"] as? String,"invalidInput")
        XCTAssertEqual(try run("{"+id+",\"operation\":\"place\",\"placements\":[],\"placement\":{\"pieceID\":0,\"cell\":99,\"quarterTurns\":0}}")["error"] as? String,"moveUnavailable")
        for malformed in [
            "{"+id+",\"operation\":\"generate\",\"seed\":\"2\"}",
            "{"+id+",\"operation\":\"generate\",\"placements\":[]}",
            "{"+prefix+",\"operation\":\"capabilities\",\"unknown\":true}",
            request.replacingOccurrences(of:"\"schemaVersion\":1",with:"\"schemaVersion\":1.0"),
            request.replacingOccurrences(of:"\"schemaVersion\":1",with:"\"schemaVersion\":true"),
            request.replacingOccurrences(of:"18446744073709551615",with:"18446744073709551616"),
            request.replacingOccurrences(of:"18446744073709551615",with:"01"),
            "{"+id+",\"operation\":\"place\",\"placements\":[],\"placement\":{\"pieceID\":0,\"cell\":-1,\"quarterTurns\":0}}"
        ] { XCTAssertEqual(try run(malformed)["error"] as? String,"invalidRequest",malformed) }
        XCTAssertEqual(try run(request.replacingOccurrences(of:"\"schemaVersion\":1",with:"\"schemaVersion\":2"))["error"] as? String,"unsupportedSchema")
        XCTAssertEqual(try run(request.replacingOccurrences(of:"\"recipeVersion\":1",with:"\"recipeVersion\":2"))["error"] as? String,"unsupportedRecipe")
        XCTAssertEqual(try run(request.replacingOccurrences(of:"\"easy\"",with:"\"expert\""))["error"] as? String,"unsupportedDifficulty")
        XCTAssertEqual(try decode(PictureJigsawWireV1.handle(Data(repeating:0,count:4097)))["error"] as? String,"requestTooLarge")
        XCTAssertEqual(try run("{"+id+",\"operation\":\"open\",\"placements\":["+Array(repeating:encoded,count:17).joined(separator:",")+"]}")["error"] as? String,"invalidInput")
    }
}
