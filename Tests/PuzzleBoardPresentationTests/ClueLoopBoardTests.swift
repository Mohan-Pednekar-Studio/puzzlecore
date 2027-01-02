import Foundation
import XCTest
import PuzzleMechanics
import PuzzleBoardPresentation

final class ClueLoopBoardTests: XCTestCase {
    private func state() throws -> ClueLoopBoardState {
        let puzzle = try XCTUnwrap(ClueLoopFence.generate(difficulty: .beginner, seed: 931))
        return .init(session: .init(puzzle: puzzle))
    }

    func testFocusIsEphemeralAndDurableCandidateUsesActualEngine() throws {
        let start = try state()
        let editable = try XCTUnwrap(start.presentation.editableEdgeIDs.first)
        let focus = start.applying(.focus(editable))
        XCTAssertFalse(focus.effect.requiresPersistence)
        XCTAssertEqual(start.session.record, focus.next.session.record)
        let selected = focus.next.applying(.mark(.selected))
        XCTAssertEqual(selected.effect, .markAccepted)
        XCTAssertTrue(selected.effect.requiresPersistence)
        XCTAssertEqual(selected.next.focusedMark, .selected)
        XCTAssertEqual(start.session.inputs.count, 0)
        XCTAssertEqual(selected.next.session.inputs.count, 1)
        XCTAssertEqual(selected.next.applying(.mark(.selected)).effect, .unchanged)
        let excluded = selected.next.applying(.mark(.excluded))
        XCTAssertEqual(excluded.effect, .markAccepted)
        let cleared = excluded.next.applying(.mark(.unset))
        XCTAssertEqual(cleared.effect, .markAccepted)
        let replay = try XCTUnwrap(ClueLoopSession.restore(cleared.next.session.record))
        XCTAssertEqual(ClueLoopPresentation(session: replay), cleared.next.presentation)
        let undone = cleared.next.applying(.undo)
        XCTAssertEqual(undone.effect, .undoAccepted)
        XCTAssertEqual(undone.next.focusedMark, .excluded)
        let restarted = undone.next.applying(.restart)
        XCTAssertEqual(restarted.effect, .restartAccepted)
        XCTAssertEqual(restarted.next.session.record, start.session.record)
        XCTAssertEqual(restarted.next.focusedEdgeID, editable)
        XCTAssertEqual(restarted.next.applying(.restart).effect, .unchanged)
        if let fixed = start.presentation.fixed.indices.first(where: { start.presentation.fixed[$0] != .unset }) {
            let inspection = start.applying(.focus(fixed)).next
            XCTAssertFalse(inspection.canMark)
            XCTAssertEqual(inspection.applying(.mark(.unset)).effect, .unchanged)
            XCTAssertEqual(inspection.session.record, start.session.record)
        } else {
            XCTFail("Fixture must include fixed edges")
        }
    }

    func testFocusStepsAndGeometryDirectionsAreStableAndBounded() throws {
        let start = try state()
        let first = start.applying(.focus(0)).next
        XCTAssertEqual(first.applying(.stepFocus(-1)).effect, .unchanged)
        XCTAssertEqual(first.applying(.focus(-1)).effect, .unchanged)
        XCTAssertEqual(first.applying(.stepFocus(Int.max)).effect, .unchanged)
        XCTAssertEqual(first.applying(.stepFocus(1)).next.focusedEdgeID, 1)
        XCTAssertEqual(first.applying(.moveFocus(.up)).effect, .unchanged)
        XCTAssertEqual(first.applying(.moveFocus(.right)).next.focusedEdgeID, 13)
        // Every directional move uses the literal geometry and leaves history unchanged.
        for id in start.presentation.edges.indices {
            let focus = start.applying(.focus(id)).next
            let origin = ClueLoopBoardGeometry.midpoint(of: focus.focusedEdge, in: start.presentation)
            for direction in [ClueLoopFocusDirection.up, .down, .left, .right] {
                let result = focus.applying(.moveFocus(direction))
                XCTAssertFalse(result.effect.requiresPersistence)
                XCTAssertEqual(result.next.session.record, start.session.record)
                if result.effect == .focusChanged {
                    let p = ClueLoopBoardGeometry.midpoint(of: result.next.focusedEdge, in: start.presentation)
                    switch direction {
                    case .up: XCTAssertLessThan(p.y, origin.y)
                    case .down: XCTAssertGreaterThan(p.y, origin.y)
                    case .left: XCTAssertLessThan(p.x, origin.x)
                    case .right: XCTAssertGreaterThan(p.x, origin.x)
                    }
                }
            }
        }
    }

    #if os(Linux)
    /// Guard the shared sizing contract on every visible Apple control.
    /// This is a source check, not a SwiftUI layout measurement.
    func testVisibleControlSizingSource() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: root.appendingPathComponent(
            "Sources/PuzzleBoardPresentation/ClueLoopBoardView.swift"), encoding: .utf8)
        XCTAssertTrue(source.contains(".frame(minWidth: ClueLoopBoardGeometry.controlSide, minHeight: ClueLoopBoardGeometry.controlSide)"))
        XCTAssertTrue(source.contains(".frame(width: ClueLoopBoardGeometry.controlSide, height: ClueLoopBoardGeometry.controlSide)"))
        for label in ["Label(\"Previous\"", "Label(\"Next\"", "Text(\"Undo\")", "Text(\"Restart\")", "Label(title, systemImage: symbol)"] {
            XCTAssertTrue(source.contains("minimumControlLabel(" + label), label)
        }
        for label in ["Select", "Exclude", "Clear"] {
            XCTAssertTrue(source.contains("markButton(\"" + label + "\""), label)
        }
    }
    #endif

    func testViewportAndNonoverlappingDirectTargets() throws {
        let scene = try state().presentation
        let width = ClueLoopBoardGeometry.directWidth(scene)
        XCTAssertEqual(width, 308)
        XCTAssertEqual(ClueLoopBoardGeometry.controlSide, 44)
        let viewport = try XCTUnwrap(ClueLoopBoardGeometry.viewport(scene, width: width))
        let compact = try XCTUnwrap(ClueLoopBoardGeometry.viewport(scene, width: 160))
        XCTAssertEqual(viewport.pitch, 88)
        XCTAssertEqual(viewport.height(rows: scene.rows), width)
        XCTAssertEqual(compact.height(rows: scene.rows), 160, accuracy: 0.001)
        XCTAssertNil(ClueLoopBoardGeometry.viewport(scene, width: .infinity))
        let rects = scene.edges.map { edge in
            let p = viewport.point(ClueLoopBoardGeometry.midpoint(of: edge, in: scene))
            return CGRect(x: p.x - 22, y: p.y - 22, width: 44, height: 44)
        }
        for left in rects.indices {
            for right in rects.indices where right > left {
                let overlap = rects[left].intersection(rects[right])
                XCTAssertTrue(overlap.isNull || overlap.width == 0 || overlap.height == 0)
            }
        }
    }
}
