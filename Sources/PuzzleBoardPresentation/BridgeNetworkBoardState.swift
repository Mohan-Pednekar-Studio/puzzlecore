import Foundation
import PuzzleMechanics

public enum BridgeNetworkFocusDirection: Sendable { case up, down, left, right }

public enum BridgeNetworkBoardAction: Sendable {
    case focus(Int)
    case stepFocus(Int)
    case moveFocus(BridgeNetworkFocusDirection)
    case setCount(Int)
    case undo
    case restart
}

public enum BridgeNetworkBoardEffect: Equatable, Sendable {
    case unchanged, focusChanged, countAccepted, undoAccepted, restartAccepted

    public var requiresPersistence: Bool {
        switch self {
        case .countAccepted, .undoAccepted, .restartAccepted: true
        case .unchanged, .focusChanged: false
        }
    }
}

public struct BridgeNetworkBoardUpdate: Sendable {
    public let next: BridgeNetworkBoardState
    public let effect: BridgeNetworkBoardEffect
}

/// Focus is ephemeral; only accepted engine input history is durable. Adopt
/// a candidate requiring persistence only after the consumer commits it.
public struct BridgeNetworkBoardState: Sendable {
    public let session: BridgeNetworkSession
    public let presentation: BridgeNetworkPresentation
    public let focusedEdgeID: Int

    public init(session: BridgeNetworkSession) {
        let scene = BridgeNetworkPresentation(session: session)
        self.init(session: session, scene: scene, focus: scene.edges[0].id)
    }

    private init(session: BridgeNetworkSession, scene: BridgeNetworkPresentation, focus: Int) {
        self.session = session
        presentation = scene
        focusedEdgeID = focus
    }

    public var focusedEdge: BridgeNetworkEdge { presentation.edges[focusedEdgeID] }
    public var focusedCount: Int { presentation.counts[focusedEdgeID] }
    public var legalCounts: [Int] { presentation.legalCounts[focusedEdgeID] }

    public func applying(_ action: BridgeNetworkBoardAction) -> BridgeNetworkBoardUpdate {
        func result(_ next: BridgeNetworkBoardState? = nil, _ effect: BridgeNetworkBoardEffect = .unchanged) -> BridgeNetworkBoardUpdate {
            .init(next: next ?? self, effect: effect)
        }
        func focusing(_ id: Int) -> BridgeNetworkBoardUpdate {
            guard presentation.edges.indices.contains(id), id != focusedEdgeID else { return result() }
            return result(.init(session: session, scene: presentation, focus: id), .focusChanged)
        }
        var candidate = session
        let effect: BridgeNetworkBoardEffect
        switch action {
        case .focus(let id): return focusing(id)
        case .stepFocus(let step):
            guard step == -1 || step == 1 else { return result() }
            return focusing(focusedEdgeID + step)
        case .moveFocus(let direction):
            guard let id = BridgeNetworkBoardGeometry.neighbour(of: focusedEdgeID, in: presentation, direction: direction)
            else { return result() }
            return focusing(id)
        case .setCount(let count):
            guard candidate.apply(.init(edge: focusedEdgeID, count: count)) else { return result() }
            effect = .countAccepted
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

/// Literal canonical island coordinates. Presentation adapts geometry and
/// focus only; all legal count decisions come from the neutral engine.
public enum BridgeNetworkBoardGeometry {
    public static let controlSide: CGFloat = 44
    public static let clueSide: CGFloat = 20
    public static let minimumPitch: CGFloat = 22

    public static func point(_ island: BridgeNetworkIsland) -> CGPoint {
        .init(x: CGFloat(island.column), y: CGFloat(island.row))
    }
    public static func midpoint(of edge: BridgeNetworkEdge, in scene: BridgeNetworkPresentation) -> CGPoint {
        let a = point(scene.islands[edge.from]), b = point(scene.islands[edge.to])
        return .init(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
    }
    public static func neighbour(of id: Int, in scene: BridgeNetworkPresentation,
                                 direction: BridgeNetworkFocusDirection) -> Int? {
        guard scene.edges.indices.contains(id) else { return nil }
        let origin = midpoint(of: scene.edges[id], in: scene)
        let candidates = scene.edges.compactMap { edge -> (Int, CGFloat, CGFloat)? in
            let p = midpoint(of: edge, in: scene), dx = p.x - origin.x, dy = p.y - origin.y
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
        return candidates.min {
            if $0.1 != $1.1 { return $0.1 < $1.1 }
            if $0.2 != $1.2 { return $0.2 < $1.2 }
            return $0.0 < $1.0
        }?.0
    }

    public static func viewport(_ scene: BridgeNetworkPresentation, width: CGFloat) -> BridgeNetworkBoardViewport? {
        guard width.isFinite, scene.size > 1 else { return nil }
        let pitch = (width - controlSide) / CGFloat(scene.size - 1)
        guard pitch >= minimumPitch else { return nil }
        return .init(pitch: pitch, padding: controlSide / 2)
    }

    /// Edges can cross at identical midpoints; scaling alone does not make
    /// their hit boxes distinct. Direct controls are present only when no
    /// actual edge target touches another target or a clue disk. Otherwise
    /// the ordinary Previous/Next controls remain available for every edge.
    public static func supportsDirectControls(_ scene: BridgeNetworkPresentation,
                                              viewport: BridgeNetworkBoardViewport) -> Bool {
        let centers = scene.edges.map { viewport.point(midpoint(of: $0, in: scene)) }
        let clues = scene.islands.map { viewport.point(point($0)) }
        func separated(_ a: CGPoint, _ b: CGPoint, distance: CGFloat) -> Bool {
            abs(a.x - b.x) >= distance || abs(a.y - b.y) >= distance
        }
        for i in centers.indices {
            guard clues.allSatisfy({ separated(centers[i], $0, distance: (controlSide + clueSide) / 2) })
            else { return false }
            for j in centers.indices where j > i {
                guard separated(centers[i], centers[j], distance: controlSide) else { return false }
            }
        }
        return true
    }
}

public struct BridgeNetworkBoardViewport: Sendable {
    public let pitch: CGFloat
    public let padding: CGFloat
    public func point(_ point: CGPoint) -> CGPoint {
        .init(x: padding + point.x * pitch, y: padding + point.y * pitch)
    }
    public func height(size: Int) -> CGFloat { padding * 2 + CGFloat(size - 1) * pitch }
}
