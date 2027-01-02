import Foundation
import PuzzleMechanics

public enum ClueLoopFocusDirection: Sendable { case up, down, left, right }

public enum ClueLoopBoardAction: Sendable {
    case focus(Int)
    case stepFocus(Int)
    case moveFocus(ClueLoopFocusDirection)
    case mark(ClueLoopWireMark)
    case undo
    case restart
}

public enum ClueLoopBoardEffect: Equatable, Sendable {
    case unchanged, focusChanged, markAccepted, undoAccepted, restartAccepted

    public var requiresPersistence: Bool {
        switch self {
        case .markAccepted, .undoAccepted, .restartAccepted: true
        case .unchanged, .focusChanged: false
        }
    }
}

public struct ClueLoopBoardUpdate: Sendable {
    public let next: ClueLoopBoardState
    public let effect: ClueLoopBoardEffect
}

/// Focus is ephemeral; only accepted engine input history is durable. Adopt
/// a candidate with requiresPersistence only after the consumer commits it.
public struct ClueLoopBoardState: Sendable {
    public let session: ClueLoopSession
    public let presentation: ClueLoopPresentation
    public let focusedEdgeID: Int

    public init(session: ClueLoopSession) {
        let scene = ClueLoopPresentation(session: session)
        self.init(session: session, scene: scene,
                  focus: scene.editableEdgeIDs.first ?? scene.edges[0].id)
    }

    private init(session: ClueLoopSession, scene: ClueLoopPresentation, focus: Int) {
        self.session = session
        presentation = scene
        focusedEdgeID = focus
    }

    public var focusedEdge: ClueLoopEdge { presentation.edges[focusedEdgeID] }
    public var canMark: Bool { presentation.editableEdgeIDs.contains(focusedEdgeID) }
    public var focusedMark: ClueLoopWireMark { presentation.marks[focusedEdgeID] }

    public func applying(_ action: ClueLoopBoardAction) -> ClueLoopBoardUpdate {
        func result(_ next: ClueLoopBoardState? = nil, _ effect: ClueLoopBoardEffect = .unchanged) -> ClueLoopBoardUpdate {
            .init(next: next ?? self, effect: effect)
        }
        func focusing(_ id: Int) -> ClueLoopBoardUpdate {
            guard presentation.edges.indices.contains(id), id != focusedEdgeID else { return result() }
            return result(.init(session: session, scene: presentation, focus: id), .focusChanged)
        }
        var candidate = session
        let effect: ClueLoopBoardEffect
        switch action {
        case .focus(let id): return focusing(id)
        case .stepFocus(let step):
            // Unit steps only: a Crown adapter translates each detent to ±1.
            guard step == -1 || step == 1 else { return result() }
            return focusing(focusedEdgeID + step)
        case .moveFocus(let direction):
            guard let id = ClueLoopBoardGeometry.neighbour(of: focusedEdgeID, in: presentation, direction: direction)
            else { return result() }
            return focusing(id)
        case .mark(let mark):
            let engineMark: ClueLoopMark
            switch mark {
            case .unset: engineMark = .unset
            case .excluded: engineMark = .excluded
            case .selected: engineMark = .selected
            }
            guard candidate.apply(.init(edge: focusedEdgeID, mark: engineMark)) else { return result() }
            effect = .markAccepted
        case .undo:
            guard candidate.undo() else { return result() }
            effect = .undoAccepted
        case .restart:
            guard !candidate.inputs.isEmpty else { return result() }
            candidate.restart()
            effect = .restartAccepted
        }
        return result(.init(session: candidate, scene: .init(session: candidate), focus: focusedEdgeID), effect)
    }
}

/// All coordinates derive from the literal projection, never from a solver.
public enum ClueLoopBoardGeometry {
    public static func midpoint(of edge: ClueLoopEdge, in scene: ClueLoopPresentation) -> CGPoint {
        let a = scene.vertices[edge.from], b = scene.vertices[edge.to]
        return .init(x: CGFloat(a.x + b.x) / 2, y: CGFloat(a.y + b.y) / 2)
    }

    public static func neighbour(of id: Int, in scene: ClueLoopPresentation,
                                 direction: ClueLoopFocusDirection) -> Int? {
        guard scene.edges.indices.contains(id) else { return nil }
        let origin = midpoint(of: scene.edges[id], in: scene)
        let candidates = scene.edges.compactMap { edge -> (Int, CGFloat, CGFloat)? in
            let p = midpoint(of: edge, in: scene)
            let dx = p.x - origin.x, dy = p.y - origin.y
            let forward: CGFloat, cross: CGFloat
            switch direction {
            case .up: forward = -dy; cross = abs(dx)
            case .down: forward = dy; cross = abs(dx)
            case .left: forward = -dx; cross = abs(dy)
            case .right: forward = dx; cross = abs(dy)
            }
            guard forward > 0 else { return nil }
            return (edge.id, forward * forward + cross * cross, cross)
        }
        // Nearest geometric edge; prefer straight movement, then stable ID.
        return candidates.min {
            if $0.1 != $1.1 { return $0.1 < $1.1 }
            if $0.2 != $1.2 { return $0.2 < $1.2 }
            return $0.0 < $1.0
        }?.0
    }

    public static let minimumDirectPitch: CGFloat = 88
    public static let controlSide: CGFloat = 44

    /// Two edge midpoint hit boxes cannot overlap at 88-point pitch.
    public static func directWidth(_ scene: ClueLoopPresentation) -> CGFloat {
        CGFloat(scene.columns) * minimumDirectPitch + controlSide
    }

    public static func viewport(_ scene: ClueLoopPresentation, width: CGFloat) -> ClueLoopBoardViewport? {
        guard width.isFinite, width > controlSide, scene.columns > 0, scene.rows > 0 else { return nil }
        return .init(pitch: (width - controlSide) / CGFloat(scene.columns), padding: controlSide / 2)
    }
}

public struct ClueLoopBoardViewport: Sendable {
    public let pitch: CGFloat
    public let padding: CGFloat
    public func point(_ point: CGPoint) -> CGPoint {
        .init(x: padding + point.x * pitch, y: padding + point.y * pitch)
    }
    public func height(rows: Int) -> CGFloat { padding * 2 + CGFloat(rows) * pitch }
}
