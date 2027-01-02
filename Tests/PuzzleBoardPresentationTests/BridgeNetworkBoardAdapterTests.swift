import Foundation
import XCTest
import PuzzleMechanics
@testable import PuzzleBoardPresentation

final class BridgeNetworkBoardAdapterTests: XCTestCase {
    private func initial(_ band: Difficulty = .beginner, seed: UInt64 = 42) throws -> BridgeNetworkBoardState {
        .init(session: .init(puzzle: try XCTUnwrap(BridgeNetwork.generate(difficulty: band, seed: seed))))
    }

    func testActualBothBandCompletionAndCandidatePersistence() throws {
        let witnesses: [(Difficulty, [Int])] = [
            (.beginner, [1,2,1,1,1,0,2,1]),
            (.easy, [2,1,1,1,1,1,2,1,0,1])
        ]
        for (difficulty, solution) in witnesses {
            let root = try initial(difficulty)
            var state = root
            for id in solution.indices where solution[id] > 0 {
                let focused = state.applying(.focus(id))
                XCTAssertFalse(focused.effect.requiresPersistence)
                state = focused.next
                XCTAssertTrue(state.legalCounts.contains(solution[id]))
                let update = state.applying(.setCount(solution[id]))
                XCTAssertEqual(update.effect, .countAccepted)
                XCTAssertTrue(update.effect.requiresPersistence)
                XCTAssertNotEqual(update.next.session.record, state.session.record)
                XCTAssertEqual(state.focusedCount, 0, "Uncommitted candidate cannot mutate the prior state")
                state = update.next
                XCTAssertEqual(state.focusedCount, solution[id])
                XCTAssertEqual(state.presentation, BridgeNetworkPresentation(session: state.session))
                XCTAssertEqual(state.applying(.setCount(solution[id])).effect, .unchanged)
            }
            XCTAssertTrue(state.presentation.solved)
            XCTAssertTrue(state.presentation.legalCounts.allSatisfy(\.isEmpty))
            XCTAssertEqual(state.applying(.setCount(0)).effect, .unchanged)
            XCTAssertEqual(state.session.record, try XCTUnwrap(BridgeNetworkSession.restore(state.session.record)).record)
            let undone = state.applying(.undo)
            XCTAssertEqual(undone.effect,.undoAccepted)
            XCTAssertFalse(undone.next.presentation.solved)
            let restarted = state.applying(.restart)
            XCTAssertEqual(restarted.effect,.restartAccepted)
            XCTAssertTrue(restarted.next.session.inputs.isEmpty)
            XCTAssertEqual(restarted.next.presentation,root.presentation)
            XCTAssertEqual(root.applying(.restart).effect,.unchanged)
            XCTAssertEqual(root.applying(.undo).effect,.unchanged)
        }
    }

    func testFocusProgressAndCanonicalGeometryNoWrap() throws {
        var s = try initial(.easy)
        let scene = s.presentation
        XCTAssertEqual(s.focusedEdgeID, 0)
        XCTAssertEqual(s.applying(.stepFocus(-1)).effect,.unchanged)
        XCTAssertEqual(s.applying(.stepFocus(100)).effect,.unchanged)
        XCTAssertEqual(s.applying(.focus(-1)).effect,.unchanged)
        for edge in scene.edges {
            XCTAssertEqual(s.focusedEdgeID, edge.id)
            let a = scene.islands[edge.from], b = scene.islands[edge.to]
            let p = BridgeNetworkBoardGeometry.midpoint(of: edge, in: scene)
            XCTAssertEqual(p.x,CGFloat(a.column + b.column)/2)
            XCTAssertEqual(p.y,CGFloat(a.row + b.row)/2)
            XCTAssertEqual(s.focusedEdge, edge)
            XCTAssertTrue(s.session.inputs.isEmpty)
            let next = s.applying(.stepFocus(1))
            if edge.id < scene.edges.count-1 { XCTAssertEqual(next.effect,.focusChanged) }
            else { XCTAssertEqual(next.effect,.unchanged) }
            s = next.next
        }
        XCTAssertEqual(s.focusedEdgeID,scene.edges.count-1)
        for _ in 1..<scene.edges.count { s=s.applying(.stepFocus(-1)).next }
        XCTAssertEqual(s.focusedEdgeID,0)
        XCTAssertEqual(s.applying(.setCount(-1)).effect,.unchanged)
        XCTAssertEqual(s.applying(.setCount(3)).effect,.unchanged)
        // Geometry navigation follows a real directional candidate where one
        // exists. Sequential focus still reaches same-midpoint alternatives.
        let directions: [(BridgeNetworkFocusDirection,CGFloat)] = [(.right,1),(.left,-1)]
        for (direction,sign) in directions {
            if let id=BridgeNetworkBoardGeometry.neighbour(of:s.focusedEdgeID,in:scene,direction:direction) {
                let a=BridgeNetworkBoardGeometry.midpoint(of:s.focusedEdge,in:scene)
                let b=BridgeNetworkBoardGeometry.midpoint(of:scene.edges[id],in:scene)
                XCTAssertGreaterThan((b.x-a.x)*sign,0)
                XCTAssertEqual(s.applying(.moveFocus(direction)).next.focusedEdgeID,id)
            }
        }
    }

    func testActualBlockedCrossingAndClueConflictFromEngine() throws {
        let root = try XCTUnwrap((0..<64).compactMap { try? initial(.easy,seed:UInt64($0)) }.first { state in
            let scene=state.presentation
            return scene.edges.contains { e in
                var candidate=state.session
                guard candidate.apply(.init(edge:e.id,count:1)) else { return false }
                return BridgeNetworkPresentation(session:candidate).legalCounts.contains(where:\.isEmpty)
            }
        })
        let edge=try XCTUnwrap(root.presentation.edges.first { e in
            var candidate=root.session
            guard candidate.apply(.init(edge:e.id,count:1)) else {return false}
            return BridgeNetworkPresentation(session:candidate).legalCounts.contains(where:\.isEmpty)
        })
        let placed=root.applying(.focus(edge.id)).next.applying(.setCount(1)).next
        let blocked=try XCTUnwrap(placed.presentation.edges.first(where:{placed.presentation.legalCounts[$0.id].isEmpty}))
        let focused=placed.applying(.focus(blocked.id)).next
        XCTAssertEqual(focused.legalCounts,[])
        XCTAssertEqual(focused.applying(.setCount(1)).effect,.unchanged)
        XCTAssertEqual(focused.applying(.setCount(2)).effect,.unchanged)
        let cleared=focused.applying(.focus(edge.id)).next.applying(.setCount(0)).next
        XCTAssertEqual(cleared.presentation.counts,root.presentation.counts)
        XCTAssertTrue(cleared.applying(.focus(blocked.id)).next.legalCounts.contains(2))
        let anchor=try initial()
        let clue=try XCTUnwrap(anchor.presentation.islands.first(where:{$0.clue==1}))
        let incident=try XCTUnwrap(anchor.presentation.edges.first(where:{$0.from==clue.id||$0.to==clue.id}))
        let overfilled=anchor.applying(.focus(incident.id)).next.applying(.setCount(2)).next
        XCTAssertTrue(overfilled.presentation.islandConflicts.contains(clue.id))
        XCTAssertFalse(overfilled.presentation.solved)
    }

    func testCompactViewportAndActualNonOverlappingDirectControls() throws {
        let root=try initial()
        let scene=root.presentation
        XCTAssertNil(BridgeNetworkBoardGeometry.viewport(scene,width: .infinity))
        XCTAssertNil(BridgeNetworkBoardGeometry.viewport(scene,width: 131))
        let watch=try XCTUnwrap(BridgeNetworkBoardGeometry.viewport(scene,width:132))
        XCTAssertEqual(watch.pitch,22)
        XCTAssertEqual(watch.height(size:scene.size),132)
        XCTAssertFalse(BridgeNetworkBoardGeometry.supportsDirectControls(scene,viewport:watch))
        XCTAssertEqual(watch.point(.zero),CGPoint(x:22,y:22))
        XCTAssertEqual(watch.point(CGPoint(x:4,y:4)),CGPoint(x:110,y:110))
        let wide=try XCTUnwrap(BridgeNetworkBoardGeometry.viewport(scene,width:500))
        XCTAssertTrue(BridgeNetworkBoardGeometry.supportsDirectControls(scene,viewport:wide))
        var sawCoincident=false
        for seed in 0..<128 {
            let s=try initial(.easy,seed:UInt64(seed)).presentation
            let points=s.edges.map{BridgeNetworkBoardGeometry.midpoint(of:$0,in:s)}
            if points.indices.contains(where:{ i in points.indices.contains(where:{ j in i<j && points[i]==points[j] }) }) {
                sawCoincident=true
                let enormous=try XCTUnwrap(BridgeNetworkBoardGeometry.viewport(s,width:4000))
                XCTAssertFalse(BridgeNetworkBoardGeometry.supportsDirectControls(s,viewport:enormous))
                break
            }
        }
        XCTAssertTrue(sawCoincident,"A real equal-midpoint crossing must select compact controls instead of overlapping targets")
    }
}
