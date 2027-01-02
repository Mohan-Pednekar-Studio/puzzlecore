import Foundation
import PuzzleMechanics

/// A consumer-owned observation identifier is opaque here. It represents
/// an already authoritative local observation; the consumer must ensure
/// correct scope and never reuse it across durable revisions (including ABA).
public struct DedicatedPracticeObservation: Equatable, Sendable {
    public let record: DedicatedPracticeRecord
    public let token: String

    public init?(record: DedicatedPracticeRecord, token: String) {
        guard !token.isEmpty, token.utf8.count <= 512 else { return nil }
        self.record = record
        self.token = token
    }
}

/// Preserve family-specific input semantics: Clue Loop's mark 2 is a
/// selected segment, Bridge Network's count 2 is a double bridge.
public enum DedicatedPracticeBoardAction: Sendable {
    case clueLoop(ClueLoopBoardAction)
    case bridgeNetwork(BridgeNetworkBoardAction)
}

fileprivate enum DedicatedPracticeBoardProjection: Sendable {
    case clueLoop(ClueLoopBoardState)
    case bridgeNetwork(BridgeNetworkBoardState)
}

public enum DedicatedPracticeBoardEffect: Equatable, Sendable {
    case inputAccepted, undoAccepted, restartAccepted
}

/// Immutable candidate, not an acknowledged save. Only the consumer's
/// atomic compare-and-swap may authoritatively acknowledge this transition.
public struct DedicatedPracticeBoardProposal: Sendable {
    public let expected: DedicatedPracticeObservation
    public let record: DedicatedPracticeRecord
    public let effect: DedicatedPracticeBoardEffect
    fileprivate let projection: DedicatedPracticeBoardProjection
}

/// A visible restart press is merely a confirmation request. The consumer
/// serializes its dialog and its durable writer; discard the ticket on cancel.
public struct DedicatedPracticeRestartTicket: Sendable {
    public let expected: DedicatedPracticeObservation
}

public enum DedicatedPracticeBoardUpdate: Sendable {
    case unchanged
    case unavailable
    case focus(DedicatedPracticeBoardState)
    case confirmation(DedicatedPracticeRestartTicket)
    case proposal(DedicatedPracticeBoardProposal)
}

/// One neutral facade for the existing board states, never a new renderer,
/// solver, save store or product route. A consumer must serialize confirmed
/// proposals and fence unknown/stale persistence until authoritative reopen.
public struct DedicatedPracticeBoardState: Sendable {
    public let observation: DedicatedPracticeObservation
    fileprivate let projection: DedicatedPracticeBoardProjection

    public var record: DedicatedPracticeRecord { observation.record }
    public var family: DedicatedPracticeFamily { record.family }
    public var clueLoopState: ClueLoopBoardState? {
        if case .clueLoop(let state) = projection { return state }
        return nil
    }
    public var bridgeNetworkState: BridgeNetworkBoardState? {
        if case .bridgeNetwork(let state) = projection { return state }
        return nil
    }
    public var focusedEdgeID: Int {
        switch projection {
        case .clueLoop(let state): state.focusedEdgeID
        case .bridgeNetwork(let state): state.focusedEdgeID
        }
    }
    public var canUndo: Bool { !record.history.isEmpty }

    private init(observation: DedicatedPracticeObservation, projection: DedicatedPracticeBoardProjection) {
        self.observation = observation
        self.projection = projection
    }

    /// Use the immutable accepted record and actual neutral engine replay,
    /// off the UI thread as needed. Never manufacture a different seed or
    /// overwrite an incompatible observation.
    public init?(observation: DedicatedPracticeObservation) {
        let record = observation.record
        guard let seed = UInt64(record.seed) else { return nil }
        let projection: DedicatedPracticeBoardProjection
        switch record.family {
        case .clueLoopFence:
            guard record.schemaVersion == ClueLoopFenceWireV1.schemaVersion,
                  let puzzle = ClueLoopFence.replay(recipeVersion: record.recipeVersion,
                                                  difficulty: record.difficulty, seed: seed) else { return nil }
            var session = ClueLoopSession(puzzle: puzzle)
            for pair in record.history {
                guard pair.count == 2, let mark = Self.engineMark(pair[1]),
                      session.apply(.init(edge: pair[0], mark: mark)) else { return nil }
            }
            projection = .clueLoop(.init(session: session))
        case .bridgeNetwork:
            guard record.schemaVersion == BridgeNetworkWireV1.schemaVersion,
                  let puzzle = BridgeNetwork.replay(recipeVersion: record.recipeVersion,
                                                   difficulty: record.difficulty, seed: seed) else { return nil }
            var session = BridgeNetworkSession(puzzle: puzzle)
            for pair in record.history {
                guard pair.count == 2, session.apply(.init(edge: pair[0], count: pair[1])) else { return nil }
            }
            projection = .bridgeNetwork(.init(session: session))
        }
        self.init(observation: observation, projection: projection)
    }

    private static func engineMark(_ value: Int) -> ClueLoopMark? {
        guard let mark = ClueLoopWireMark(rawValue: value) else { return nil }
        switch mark {
        case .unset: return .unset
        case .excluded: return .excluded
        case .selected: return .selected
        }
    }
    private static func wireMark(_ mark: ClueLoopMark) -> Int {
        switch mark {
        case .unset: return ClueLoopWireMark.unset.rawValue
        case .excluded: return ClueLoopWireMark.excluded.rawValue
        case .selected: return ClueLoopWireMark.selected.rawValue
        }
    }
    private func candidate(_ projection: DedicatedPracticeBoardProjection,
                           effect: DedicatedPracticeBoardEffect) -> DedicatedPracticeBoardUpdate {
        let history: [[Int]]
        switch projection {
        case .clueLoop(let next):
            history = next.session.inputs.map { [$0.edge, Self.wireMark($0.mark)] }
        case .bridgeNetwork(let next):
            history = next.session.inputs.map { [$0.edge, $0.count] }
        }
        guard let accepted = DedicatedPracticeRecord.validate(family: family, schemaVersion: record.schemaVersion,
            recipeVersion: record.recipeVersion, difficulty: record.difficulty, seed: record.seed,
            history: history), accepted != record else { return .unavailable }
        return .proposal(.init(expected: observation, record: accepted, effect: effect, projection: projection))
    }

    /// A normal UI action may move focus, request confirmation or produce an
    /// accepted engine candidate. No persisted state is adopted here.
    public func applying(_ action: DedicatedPracticeBoardAction) -> DedicatedPracticeBoardUpdate {
        switch (projection, action) {
        case (.clueLoop(let state), .clueLoop(let action)):
            if case .restart = action {
                return canUndo ? .confirmation(.init(expected: observation)) : .unchanged
            }
            let update = state.applying(action)
            switch update.effect {
            case .unchanged: return .unchanged
            case .focusChanged: return .focus(.init(observation: observation, projection: .clueLoop(update.next)))
            case .markAccepted: return candidate(.clueLoop(update.next), effect: .inputAccepted)
            case .undoAccepted: return candidate(.clueLoop(update.next), effect: .undoAccepted)
            case .restartAccepted: return .unavailable
            }
        case (.bridgeNetwork(let state), .bridgeNetwork(let action)):
            if case .restart = action {
                return canUndo ? .confirmation(.init(expected: observation)) : .unchanged
            }
            let update = state.applying(action)
            switch update.effect {
            case .unchanged: return .unchanged
            case .focusChanged: return .focus(.init(observation: observation, projection: .bridgeNetwork(update.next)))
            case .countAccepted: return candidate(.bridgeNetwork(update.next), effect: .inputAccepted)
            case .undoAccepted: return candidate(.bridgeNetwork(update.next), effect: .undoAccepted)
            case .restartAccepted: return .unavailable
            }
        default: return .unavailable
        }
    }

    /// Confirmation must refer to the current authoritative observation.
    /// The consumer owns dialog lifetime/one-shot invocation and cancels
    /// without calling this method. This value alone is not a durable receipt.
    public func confirmingRestart(_ ticket: DedicatedPracticeRestartTicket) -> DedicatedPracticeBoardUpdate {
        guard ticket.expected == observation, canUndo else { return .unavailable }
        switch projection {
        case .clueLoop(let state):
            let update = state.applying(.restart)
            guard update.effect == .restartAccepted else { return .unavailable }
            return candidate(.clueLoop(update.next), effect: .restartAccepted)
        case .bridgeNetwork(let state):
            let update = state.applying(.restart)
            guard update.effect == .restartAccepted else { return .unavailable }
            return candidate(.bridgeNetwork(update.next), effect: .restartAccepted)
        }
    }

    /// Call only after a successful atomic consumer CAS on the proposal's
    /// exact scope/identity/expected token. A stale/incorrect receipt cannot
    /// expose its candidate. A false/unknown write result requires the
    /// consumer to fence and authoritatively reopen, not fabricate a token.
    public func adopting(_ proposal: DedicatedPracticeBoardProposal,
                         acknowledged: DedicatedPracticeObservation) -> Self? {
        guard proposal.expected == observation, acknowledged.token != observation.token,
              acknowledged.record == proposal.record else { return nil }
        // Focus may have moved while the durable write was in flight. Adopt
        // the exact acknowledged session, retaining the current ephemeral
        // selection through the existing family-specific focus reducer.
        let focusedProjection: DedicatedPracticeBoardProjection
        switch proposal.projection {
        case .clueLoop(let next):
            focusedProjection = .clueLoop(next.applying(.focus(focusedEdgeID)).next)
        case .bridgeNetwork(let next):
            focusedProjection = .bridgeNetwork(next.applying(.focus(focusedEdgeID)).next)
        }
        return .init(observation: acknowledged, projection: focusedProjection)
    }
}
