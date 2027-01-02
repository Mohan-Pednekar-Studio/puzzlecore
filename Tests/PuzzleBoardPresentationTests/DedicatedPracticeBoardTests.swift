import Foundation
import XCTest
@testable import PuzzleMechanics
@testable import PuzzleBoardPresentation

final class DedicatedPracticeBoardTests: XCTestCase {
    private func observation(_ family: DedicatedPracticeFamily, difficulty: Difficulty = .beginner,
                             token: String = "initial") throws -> DedicatedPracticeObservation {
        let record = try XCTUnwrap(DedicatedPracticeRecord.validate(family: family, schemaVersion: 1,
            recipeVersion: 1, difficulty: difficulty, seed: "42", history: []))
        return try XCTUnwrap(DedicatedPracticeObservation(record: record, token: token))
    }
    private func proposal(_ update: DedicatedPracticeBoardUpdate, file: StaticString = #filePath,
                          line: UInt = #line) throws -> DedicatedPracticeBoardProposal {
        guard case .proposal(let value) = update else {
            XCTFail("Expected a durable candidate.", file: file, line: line)
            throw Failure.wrongUpdate
        }
        return value
    }
    private enum Failure: Error { case wrongUpdate }
    private func accept(_ state: DedicatedPracticeBoardState, _ p: DedicatedPracticeBoardProposal,
                        token: String) throws -> DedicatedPracticeBoardState {
        let receipt = try XCTUnwrap(DedicatedPracticeObservation(record:p.record, token:token))
        return try XCTUnwrap(state.adopting(p,acknowledged:receipt))
    }
    private func focus(_ state: DedicatedPracticeBoardState, edge: Int) throws -> DedicatedPracticeBoardState {
        let action: DedicatedPracticeBoardAction = state.family == .clueLoopFence ? .clueLoop(.focus(edge)) : .bridgeNetwork(.focus(edge))
        switch state.applying(action) {
        case .focus(let next):
            XCTAssertEqual(next.observation,state.observation)
            return next
        case .unchanged:
            XCTAssertEqual(state.focusedEdgeID,edge)
            return state
        default: XCTFail("Focus must not persist.");throw Failure.wrongUpdate
        }
    }
    func testBothActualFamiliesShareCandidateReceiptWithoutAdoptingEarly() throws {
        for family in DedicatedPracticeFamily.allCases {
            for difficulty in [Difficulty.beginner,.easy] {
                let root = try XCTUnwrap(DedicatedPracticeBoardState(observation:observation(family,difficulty:difficulty)))
                let edge = family == .clueLoopFence
                    ? try XCTUnwrap(root.clueLoopState?.presentation.editableEdgeIDs.first) : 0
                let focused=try focus(root,edge:edge)
                XCTAssertEqual(focused.focusedEdgeID,edge)
                let action: DedicatedPracticeBoardAction = family == .clueLoopFence ? .clueLoop(.mark(.selected)) : .bridgeNetwork(.setCount(2))
                let proposed=try proposal(focused.applying(action))
                XCTAssertEqual(proposed.effect,.inputAccepted)
                XCTAssertEqual(proposed.expected,root.observation)
                XCTAssertEqual(proposed.record.history,[[edge,2]])
                XCTAssertEqual(root.record.history,[])
                XCTAssertEqual(focused.record.history,[])
                // Same token and wrong record cannot acknowledge a proposal.
                XCTAssertNil(focused.adopting(proposed,acknowledged:try XCTUnwrap(.init(record:proposed.record,token:root.observation.token))))
                XCTAssertNil(focused.adopting(proposed,acknowledged:try XCTUnwrap(.init(record:root.record,token:"wrong"))))
                let accepted = try accept(focused,proposed,token:"rev-1")
                XCTAssertEqual(accepted.record,proposed.record)
                XCTAssertEqual(accepted.family,family)
                XCTAssertEqual(accepted.clueLoopState != nil,family == .clueLoopFence)
                XCTAssertEqual(accepted.bridgeNetworkState != nil,family == .bridgeNetwork)
                XCTAssertNil(accepted.adopting(proposed,acknowledged:try XCTUnwrap(.init(record:proposed.record,token:"late"))))
                let recordBytes=try XCTUnwrap(accepted.record.encodedJSON())
                let restored=try XCTUnwrap(DedicatedPracticeRecord.decode(recordBytes,expectedFamily:family))
                let reopened=try XCTUnwrap(DedicatedPracticeBoardState(observation:try XCTUnwrap(.init(record:restored,token:"rev-1"))))
                XCTAssertEqual(reopened.clueLoopState?.presentation,accepted.clueLoopState?.presentation)
                XCTAssertEqual(reopened.bridgeNetworkState?.presentation,accepted.bridgeNetworkState?.presentation)
                let undo: DedicatedPracticeBoardAction = family == .clueLoopFence ? .clueLoop(.undo) : .bridgeNetwork(.undo)
                let undone=try proposal(accepted.applying(undo))
                XCTAssertEqual(undone.effect,.undoAccepted)
                XCTAssertEqual(undone.record,root.record)
                XCTAssertEqual(accepted.record.history,[[edge,2]])
                let restoredRoot=try accept(accepted,undone,token:"rev-2")
                XCTAssertEqual(restoredRoot.record,root.record)
                // History ABA is not the same consumer observation.
                XCTAssertNotEqual(restoredRoot.observation,root.observation)
                XCTAssertNil(restoredRoot.adopting(proposed,acknowledged:try XCTUnwrap(.init(record:proposed.record,token:"late-ABA"))))
            }
        }
    }
    func testTypedActionCrossFamilyAndRestartConfirmationNeverPersistOnIntent() throws {
        for family in DedicatedPracticeFamily.allCases {
            var state=try XCTUnwrap(DedicatedPracticeBoardState(observation:observation(family)))
            let wrong: DedicatedPracticeBoardAction = family == .clueLoopFence ? .bridgeNetwork(.setCount(2)) : .clueLoop(.mark(.selected))
            guard case .unavailable = state.applying(wrong) else { return XCTFail("Cross-family action accepted") }
            let restart: DedicatedPracticeBoardAction = family == .clueLoopFence ? .clueLoop(.restart) : .bridgeNetwork(.restart)
            guard case .unchanged = state.applying(restart) else { return XCTFail("Empty restart should do nothing") }
            let edge = family == .clueLoopFence ? try XCTUnwrap(state.clueLoopState?.presentation.editableEdgeIDs.first) : 0
            state=try focus(state,edge:edge)
            let action: DedicatedPracticeBoardAction = family == .clueLoopFence ? .clueLoop(.mark(.excluded)) : .bridgeNetwork(.setCount(1))
            let moved=try proposal(state.applying(action))
            state=try accept(state,moved,token:"rev-1")
            guard case .confirmation(let ticket) = state.applying(restart) else { return XCTFail("Restart bypassed confirmation") }
            XCTAssertEqual(ticket.expected,state.observation)
            XCTAssertEqual(state.record.history,[[edge,1]])
            // Cancel just discards the ticket; there is no candidate/receipt.
            XCTAssertEqual(state.record.history,[[edge,1]])
            let otherAction: DedicatedPracticeBoardAction = family == .clueLoopFence ? .clueLoop(.mark(.selected)) : .bridgeNetwork(.setCount(2))
            let changed=try proposal(state.applying(otherAction))
            let later=try accept(state,changed,token:"rev-2")
            guard case .unavailable = later.confirmingRestart(ticket) else { return XCTFail("Stale ticket accepted") }
            let undo: DedicatedPracticeBoardAction = family == .clueLoopFence ? .clueLoop(.undo) : .bridgeNetwork(.undo)
            let aba=try accept(later,proposal(later.applying(undo)),token:"rev-3")
            XCTAssertEqual(aba.record,state.record)
            guard case .unavailable = aba.confirmingRestart(ticket) else { return XCTFail("ABA restart ticket accepted") }
            guard case .confirmation(let fresh) = aba.applying(restart) else { return XCTFail("New confirmation unavailable") }
            let confirmed=try proposal(aba.confirmingRestart(fresh))
            XCTAssertEqual(confirmed.effect,.restartAccepted)
            XCTAssertEqual(confirmed.record.history,[])
            XCTAssertEqual(aba.record.history,[[edge,1]])
            let clear=try accept(aba,confirmed,token:"rev-4")
            XCTAssertFalse(clear.canUndo)
            guard case .unavailable = clear.confirmingRestart(fresh) else { return XCTFail("Old confirmation accepted after durable restart") }
        }
        XCTAssertNil(DedicatedPracticeObservation(record:try observation(.bridgeNetwork).record,token:""))
    }
    func testAdoptingDurableProposalRetainsLatestEphemeralSelection() throws {
        for family in DedicatedPracticeFamily.allCases {
            for difficulty in [Difficulty.beginner, .easy] {
                var state = try XCTUnwrap(DedicatedPracticeBoardState(
                    observation: observation(family, difficulty: difficulty)))
                let edges: [Int] = family == .clueLoopFence
                    ? try XCTUnwrap(state.clueLoopState?.presentation.editableEdgeIDs) : [0, 1]
                XCTAssertGreaterThanOrEqual(edges.count, 2)
                let first = edges[0], second = edges[1]
                state = try focus(state, edge: first)
                let input: DedicatedPracticeBoardAction = family == .clueLoopFence
                    ? .clueLoop(.mark(.selected)) : .bridgeNetwork(.setCount(2))
                let pending = try proposal(state.applying(input))
                // While persistence is in flight, an ordinary focus-only
                // action retains the same accepted observation.
                let laterFocus = try focus(state, edge: second)
                XCTAssertEqual(laterFocus.observation, pending.expected)
                let accepted = try accept(laterFocus, pending, token: "rev-1")
                XCTAssertEqual(accepted.focusedEdgeID, second)
                XCTAssertEqual(accepted.record.history, [[first, 2]])
                XCTAssertEqual(accepted.record, pending.record)
                let nextInput = try proposal(accepted.applying(input))
                XCTAssertEqual(nextInput.record.history, [[first, 2], [second, 2]])
                let withBoth = try accept(accepted, nextInput, token: "rev-2")

                let undo: DedicatedPracticeBoardAction = family == .clueLoopFence
                    ? .clueLoop(.undo) : .bridgeNetwork(.undo)
                let pendingUndo = try proposal(withBoth.applying(undo))
                let focusDuringUndo = try focus(withBoth, edge: first)
                let undone = try accept(focusDuringUndo, pendingUndo, token: "rev-3")
                XCTAssertEqual(undone.focusedEdgeID, first)
                XCTAssertEqual(undone.record.history, [[first, 2]])

                let restart: DedicatedPracticeBoardAction = family == .clueLoopFence
                    ? .clueLoop(.restart) : .bridgeNetwork(.restart)
                guard case .confirmation(let ticket) = undone.applying(restart) else {
                    return XCTFail("Expected restart confirmation")
                }
                let pendingRestart = try proposal(undone.confirmingRestart(ticket))
                let focusDuringRestart = try focus(undone, edge: second)
                let restarted = try accept(focusDuringRestart, pendingRestart, token: "rev-4")
                XCTAssertEqual(restarted.focusedEdgeID, second)
                XCTAssertEqual(restarted.record.history, [])
                XCTAssertEqual(restarted.record, pendingRestart.record)
            }
        }
    }

    func testGenuineBothFamiliesTerminalAcceptedRecordsRemainEngineAuthority() throws {
        let bridge=try observation(.bridgeNetwork)
        var state=try XCTUnwrap(DedicatedPracticeBoardState(observation:bridge))
        let solution=[1,2,1,1,1,0,2,1]
        var revision=0
        for edge in solution.indices where solution[edge]>0 {
            state=try focus(state,edge:edge)
            revision += 1
            let p=try proposal(state.applying(.bridgeNetwork(.setCount(solution[edge]))))
            state=try accept(state,p,token:"b-\(revision)")
        }
        XCTAssertEqual(state.bridgeNetworkState?.presentation.solved,true)
        let data=try XCTUnwrap(state.record.openRequest())
        let reply=try XCTUnwrap(JSONSerialization.jsonObject(with:DedicatedPracticeWireV1.handle(data,expectedFamily:.bridgeNetwork)) as? [String:Any])
        XCTAssertEqual((reply["board"] as? [String:Any])?["solved"] as? Bool,true)
        // Reuse the protected engine's finite solution fixture in the test
        // only. No reference answer is used by the board facade.
        let root = try observation(.clueLoopFence)
        var loop=try XCTUnwrap(DedicatedPracticeBoardState(observation:root))
        let puzzle=try XCTUnwrap(loop.clueLoopState?.session.puzzle)
        let answer=ClueLoopFence.marks(try XCTUnwrap(ClueLoopFence.matches(puzzle.clues,puzzle.fixed).first))
        var loopRevision=0
        for edge in answer.indices where answer[edge] == .selected && puzzle.fixed[edge] == .unset {
            loop=try focus(loop,edge:edge)
            loopRevision += 1
            let p=try proposal(loop.applying(.clueLoop(.mark(.selected))))
            loop=try accept(loop,p,token:"loop-\(loopRevision)")
        }
        XCTAssertEqual(loop.clueLoopState?.presentation.solved,true)
        let loopReply=try XCTUnwrap(JSONSerialization.jsonObject(with:DedicatedPracticeWireV1.handle(try XCTUnwrap(loop.record.openRequest()),expectedFamily:.clueLoopFence)) as? [String:Any])
        XCTAssertEqual(loopReply["history"] as? [[Int]],loop.record.history)
        XCTAssertEqual((loopReply["board"] as? [String:Any])?["marks"] as? [Int],
                       loop.clueLoopState?.presentation.marks.map(\.rawValue))
        XCTAssertEqual((loopReply["board"] as? [String:Any])?["solved"] as? Bool,true)
    }
}
