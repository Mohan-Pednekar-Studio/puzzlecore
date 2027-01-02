import Foundation
import XCTest
import PuzzleMechanics
@testable import PuzzleBoardPresentation

final class PictureJigsawBoardTests: XCTestCase {
    private func newBoard(_ difficulty: Difficulty, seed: UInt64 = 42) throws -> PictureJigsawBoardState {
        let puzzle = try XCTUnwrap(PictureJigsawGenerator.generate(difficulty: difficulty, seed: seed))
        return try XCTUnwrap(PictureJigsawBoardState(session: PictureJigsawSession(puzzle: puzzle)))
    }

    private func witnessCell(_ piece: PictureJigsawPiece, scene: PictureJigsawPresentation) -> Int {
        // Test witness from actual public crop geometry, never used by UI.
        piece.imageOrigin.y / scene.unitsPerCell * scene.columns + piece.imageOrigin.x / scene.unitsPerCell
    }

    func testVisibleSelectionPlacementUndoAndPersistenceCandidate() throws {
        let initial = try newBoard(.beginner)
        let scene = initial.presentation
        XCTAssertEqual(scene.tray.count, 9)
        XCTAssertTrue(initial.cells.allSatisfy { !$0.canPlace })
        let piece = try XCTUnwrap(initial.session.puzzle.pieces.first)
        let badSelection = initial.applying(.select(pieceID: -1))
        XCTAssertEqual(badSelection.next, initial)
        XCTAssertEqual(badSelection.effect, .unchanged)

        let picked = initial.applying(.select(pieceID: piece.id))
        XCTAssertEqual(picked.effect, .selectionChanged)
        XCTAssertFalse(picked.effect.requiresPersistence)
        XCTAssertEqual(picked.next.session, initial.session)
        XCTAssertTrue(picked.next.cells.allSatisfy { $0.canPlace })
        XCTAssertFalse(picked.next.presentation.canRotate)
        XCTAssertEqual(picked.next.applying(.rotateClockwise).next, picked.next)
        XCTAssertEqual(picked.next.applying(.select(pieceID: piece.id)).next, picked.next)
        XCTAssertEqual(picked.next.applying(.clearSelection).next, initial)

        let correctCell = witnessCell(piece, scene: scene)
        let wrongCell = (correctCell + 1) % scene.cells.count
        let wrong = picked.next.applying(.place(cell: wrongCell))
        XCTAssertEqual(wrong.effect, .placementRejected)
        XCTAssertFalse(wrong.effect.requiresPersistence)
        XCTAssertEqual(wrong.next, picked.next)

        let accepted = picked.next.applying(.place(cell: correctCell))
        XCTAssertEqual(accepted.effect, .placementAccepted)
        XCTAssertTrue(accepted.effect.requiresPersistence)
        // An uncommitted candidate cannot change the original snapshot.
        XCTAssertTrue(picked.next.session.placements.isEmpty)
        XCTAssertEqual(accepted.next.session.placements,
                       [.init(pieceID: piece.id, cell: correctCell, quarterTurns: 0)])
        XCTAssertNil(accepted.next.presentation.selection)
        XCTAssertEqual(accepted.next.cells[correctCell].occupiedPieceID, piece.id)
        XCTAssertFalse(accepted.next.cells[correctCell].canPlace)
        XCTAssertFalse(accepted.next.presentation.tray.contains { $0.pieceID == piece.id })
        XCTAssertEqual(accepted.next.applying(.select(pieceID: piece.id)).next, accepted.next)

        let restoredSession = try XCTUnwrap(PictureJigsawSession.restore(puzzle: initial.session.puzzle,
                                                                       placements: accepted.next.session.placements))
        let restored = try XCTUnwrap(PictureJigsawBoardState(session: restoredSession))
        XCTAssertEqual(restored, accepted.next)
        let undo = restored.applying(.undo)
        XCTAssertTrue(undo.effect.requiresPersistence)
        XCTAssertEqual(undo.effect, .undoAccepted)
        XCTAssertEqual(undo.next, initial)
    }

    func testRotationRetainsPoseUntilActualPlacementAndCompletionIsTerminal() throws {
        var board = try newBoard(.easy)
        let initial = board
        let rotatingPiece = try XCTUnwrap(board.session.puzzle.pieces.first { $0.initialQuarterTurns != 0 })
        let selected = board.applying(.select(pieceID: rotatingPiece.id)).next
        XCTAssertTrue(selected.presentation.canRotate)
        let target = witnessCell(rotatingPiece, scene: selected.presentation)
        let unrotatedDrop = selected.applying(.place(cell: target))
        XCTAssertEqual(unrotatedDrop.effect, .placementRejected)
        XCTAssertEqual(unrotatedDrop.next, selected)
        var rotated = selected
        for relative in 1...4 {
            let update = rotated.applying(.rotateClockwise)
            XCTAssertEqual(update.effect, .selectionChanged)
            XCTAssertFalse(update.effect.requiresPersistence)
            rotated = update.next
            XCTAssertEqual(rotated.presentation.selection?.quarterTurns, relative % 4)
            XCTAssertEqual(rotated.session, initial.session)
            XCTAssertEqual(rotated.applying(.select(pieceID: rotatingPiece.id)).next, rotated)
        }
        XCTAssertEqual(rotated, selected)
        XCTAssertEqual(rotated.applying(.clearSelection).next, initial)

        for piece in initial.session.puzzle.pieces.reversed() {
            board = board.applying(.select(pieceID: piece.id)).next
            for _ in 0..<((4 - piece.initialQuarterTurns) % 4) {
                board = board.applying(.rotateClockwise).next
            }
            let accepted = board.applying(.place(cell: witnessCell(piece, scene: board.presentation)))
            XCTAssertEqual(accepted.effect, .placementAccepted)
            XCTAssertTrue(accepted.effect.requiresPersistence)
            board = accepted.next
        }
        XCTAssertTrue(board.presentation.solved)
        XCTAssertTrue(board.presentation.tray.isEmpty)
        XCTAssertFalse(board.presentation.canUndo)
        XCTAssertFalse(board.presentation.canRotate)
        XCTAssertTrue(board.cells.allSatisfy { !$0.canPlace && $0.occupiedPieceID != nil })
        let terminalActions: [PictureJigsawBoardAction] = [.select(pieceID: 0), .rotateClockwise, .place(cell: 0), .undo]
        for action in terminalActions {
            XCTAssertEqual(board.applying(action).next, board)
            XCTAssertEqual(board.applying(action).effect, .unchanged)
        }
    }

    func testBoardAndTrayUseSharedSceneTransformWithoutRecropping() throws {
        for band in [Difficulty.beginner, .easy] {
            let initial = try newBoard(band, seed: 7)
            let scene = initial.presentation
            for piece in initial.session.puzzle.pieces {
                for turns in (band == .easy ? Array(0..<4) : [0]) {
                    var picked = initial.applying(.select(pieceID: piece.id)).next
                    for _ in 0..<turns { picked = picked.applying(.rotateClockwise).next }
                    let drawing = try XCTUnwrap(picked.presentation.tray.first { $0.pieceID == piece.id })
                    for size in [CGSize(width: 88, height: 110), CGSize(width: 124, height: 80)] {
                        let tile = try XCTUnwrap(PictureJigsawViewport.tile(drawing, in: size))
                        let transformed = tile.imageTransform(drawing.sourceToScene)
                        let outline = tile.outline(drawing)
                        XCTAssertEqual(outline.count, piece.outline.count)
                        for (index, point) in piece.outline.enumerated() {
                            // Independently compose the actual crop's public origin with screen affine.
                            let x = CGFloat(point.x + piece.imageOrigin.x)
                            let y = CGFloat(point.y + piece.imageOrigin.y)
                            XCTAssertEqual(outline[index].x, transformed.a*x + transformed.c*y + transformed.tx, accuracy: 0.00001)
                            XCTAssertEqual(outline[index].y, transformed.b*x + transformed.d*y + transformed.ty, accuracy: 0.00001)
                            XCTAssertGreaterThanOrEqual(outline[index].x, -0.00001)
                            XCTAssertGreaterThanOrEqual(outline[index].y, -0.00001)
                            XCTAssertLessThanOrEqual(outline[index].x, size.width + 0.00001)
                            XCTAssertLessThanOrEqual(outline[index].y, size.height + 0.00001)
                        }
                    }
                }
                var selected = initial.applying(.select(pieceID: piece.id)).next
                for _ in 0..<((4 - piece.initialQuarterTurns) % 4) {
                    selected = selected.applying(.rotateClockwise).next
                }
                let placement = selected.applying(.place(cell: witnessCell(piece, scene: scene)))
                let placedScene = placement.next.presentation
                let placed = try XCTUnwrap(placedScene.placed.first)
                for size in [CGSize(width: 320, height: 600), CGSize(width: 844, height: 390),
                             CGSize(width: 1024, height: 768)] {
                    let board = try XCTUnwrap(PictureJigsawViewport.board(placedScene, in: size))
                    let rect = try XCTUnwrap(board.cellRect(0, in: placedScene))
                    let last = try XCTUnwrap(board.cellRect(placedScene.cells.count-1, in: placedScene))
                    XCTAssertEqual(last.maxX - rect.minX, CGFloat(placedScene.pictureWidth)*board.scale, accuracy: 0.00001)
                    XCTAssertEqual(last.maxY - rect.minY, CGFloat(placedScene.pictureHeight)*board.scale, accuracy: 0.00001)
                    XCTAssertEqual(rect.width, rect.height)
                    XCTAssertGreaterThanOrEqual(rect.minX, 0)
                    XCTAssertGreaterThanOrEqual(rect.minY, 0)
                    XCTAssertLessThanOrEqual(last.maxX, size.width + 0.00001)
                    XCTAssertLessThanOrEqual(last.maxY, size.height + 0.00001)
                    let mapped = board.imageTransform(placed.sourceToScene)
                    // Upright, accepted placement samples the actual full image rectangle.
                    XCTAssertEqual(mapped.a, board.scale)
                    XCTAssertEqual(mapped.d, board.scale)
                    XCTAssertEqual(mapped.b, 0)
                    XCTAssertEqual(mapped.c, 0)
                    XCTAssertEqual(mapped.tx, board.origin.x)
                    XCTAssertEqual(mapped.ty, board.origin.y)
                    for (index, point) in placed.clipOutline.enumerated() {
                        XCTAssertEqual(board.outline(placed)[index], mapped.point(point))
                    }
                }
            }
            XCTAssertNil(PictureJigsawViewport.board(scene, in: .zero))
            XCTAssertNil(PictureJigsawViewport.board(scene, in: .init(width: CGFloat.infinity, height: 10)))
            let viewport = try XCTUnwrap(PictureJigsawViewport.board(scene, in: .init(width: 320, height: 320)))
            XCTAssertNil(viewport.cellRect(-1, in: scene))
            XCTAssertNil(viewport.cellRect(scene.cells.count, in: scene))
            for cell in initial.cells {
                XCTAssertEqual(cell.row, cell.id / scene.columns + 1)
                XCTAssertEqual(cell.column, cell.id % scene.columns + 1)
            }
        }
    }

    func testAccessibleEdgesDescribeCurrentDisplayedPoseOnly() throws {
        let initial = try newBoard(.easy)
        for piece in initial.session.puzzle.pieces {
            var selected = initial.applying(.select(pieceID: piece.id)).next
            for _ in 0..<4 {
                let drawing = try XCTUnwrap(selected.presentation.tray.first { $0.pieceID == piece.id })
                let visible = try XCTUnwrap(PictureJigsawVisibleEdges(drawing: drawing))
                let descriptions = [visible.top, visible.right, visible.bottom, visible.left]
                for (edge, signed) in zip(descriptions, drawing.screenEdges) {
                    if signed == 0 { XCTAssertEqual(edge, .flat) }
                    else if signed > 0 { XCTAssertEqual(edge, .tab(profile: signed)) }
                    else { XCTAssertEqual(edge, .blank(profile: -signed)) }
                }
                selected = selected.applying(.rotateClockwise).next
            }
        }
    }
}
