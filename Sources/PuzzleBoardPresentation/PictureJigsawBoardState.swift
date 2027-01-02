import PuzzleMechanics

/// Visible board controls. The selected piece and its relative rotation remain
/// ephemeral, and the engine alone decides whether a placement is accepted.
public enum PictureJigsawBoardAction: Equatable, Sendable {
    case select(pieceID: Int)
    case clearSelection
    case rotateClockwise
    case place(cell: Int)
    case undo
}

public enum PictureJigsawBoardEffect: Equatable, Sendable {
    case unchanged
    case selectionChanged
    case placementRejected
    case placementAccepted
    case undoAccepted

    /// Consumers must durably commit accepted history before publishing it.
    public var requiresPersistence: Bool {
        self == .placementAccepted || self == .undoAccepted
    }
}

public struct PictureJigsawBoardUpdate: Equatable, Sendable {
    public let next: PictureJigsawBoardState
    public let effect: PictureJigsawBoardEffect
}

/// An immutable presentation snapshot; do not mutate a saved session in place.
/// Build a candidate using `applying`, commit accepted input history in the
/// consumer's own storage, then adopt `next` only if the commit succeeded.
/// A rejected move preserves the selection, its rotation, and accepted history.
public struct PictureJigsawBoardState: Equatable, Sendable {
    public let session: PictureJigsawSession
    public let presentation: PictureJigsawPresentation

    /// Opening/replaying a durable session does not restore an old tray selection.
    public init?(session: PictureJigsawSession) {
        self.init(session: session, selection: nil)
    }

    private init?(session: PictureJigsawSession, selection: PictureJigsawSelection?) {
        guard let scene = PictureJigsawPresentation.make(session: session, selection: selection) else {
            return nil
        }
        self.session = session
        self.presentation = scene
    }

    public func applying(_ action: PictureJigsawBoardAction) -> PictureJigsawBoardUpdate {
        let selection = presentation.selection
        switch action {
        case .select(let pieceID):
            guard selection?.pieceID != pieceID else { return unchanged() }
            return selected(.init(pieceID: pieceID, quarterTurns: 0))
        case .clearSelection:
            return selection == nil ? unchanged() : selected(nil)
        case .rotateClockwise:
            guard presentation.canRotate, let selection else { return unchanged() }
            // Ephemeral control rotates relative to the engine's seeded tray
            // pose. The projection validates the proposed pose.
            return selected(.init(pieceID: selection.pieceID,
                                  quarterTurns: (selection.quarterTurns + 1) % 4))
        case .place(let cell):
            guard let selection else { return unchanged() }
            var candidate = session
            // No local answer inference, snap tolerance, or legality checks.
            guard candidate.place(.init(pieceID: selection.pieceID, cell: cell,
                                        quarterTurns: selection.quarterTurns)) else {
                return .init(next: self, effect: .placementRejected)
            }
            return durable(candidate, effect: .placementAccepted)
        case .undo:
            var candidate = session
            guard candidate.undo() else { return unchanged() }
            return durable(candidate, effect: .undoAccepted)
        }
    }

    /// Row-major visible cell controls, including occupied cells. The engine
    /// exposes occupancy; availability here does not certify a correct drop.
    public var cells: [PictureJigsawCellControl] {
        presentation.cells.enumerated().map { index, piece in
            .init(id: index, row: index / presentation.columns + 1,
                  column: index % presentation.columns + 1, occupiedPieceID: piece,
                  canPlace: presentation.selection != nil && piece == nil && !presentation.solved)
        }
    }

    private func unchanged() -> PictureJigsawBoardUpdate {
        .init(next: self, effect: .unchanged)
    }

    private func selected(_ value: PictureJigsawSelection?) -> PictureJigsawBoardUpdate {
        guard let next = Self(session: session, selection: value) else { return unchanged() }
        return .init(next: next, effect: .selectionChanged)
    }

    private func durable(_ candidate: PictureJigsawSession,
                         effect: PictureJigsawBoardEffect) -> PictureJigsawBoardUpdate {
        guard let next = Self(session: candidate) else { return unchanged() }
        return .init(next: next, effect: effect)
    }
}

public struct PictureJigsawCellControl: Equatable, Sendable, Identifiable {
    public let id: Int
    public let row: Int
    public let column: Int
    public let occupiedPieceID: Int?
    public let canPlace: Bool
}

/// Shape semantics describe only what the current piece displays, not a
/// target cell, solution or move oracle. Positive/negative edge profile
/// numbers are distinct visible shapes rendered by the engine.
public enum PictureJigsawVisibleEdge: Equatable, Sendable {
    case flat
    case tab(profile: Int)
    case blank(profile: Int)

    init(signedProfile: Int) {
        self = signedProfile == 0 ? .flat :
            (signedProfile > 0 ? .tab(profile: signedProfile) : .blank(profile: -signedProfile))
    }
}

public struct PictureJigsawVisibleEdges: Equatable, Sendable {
    public let top: PictureJigsawVisibleEdge
    public let right: PictureJigsawVisibleEdge
    public let bottom: PictureJigsawVisibleEdge
    public let left: PictureJigsawVisibleEdge

    /// Screen-facing edges from the shared projection, never re-rotated by UI.
    public init?(drawing: PictureJigsawDrawing) {
        let edges = drawing.screenEdges
        guard edges.count == 4, edges.allSatisfy({ (-3...3).contains($0) }) else { return nil }
        top = .init(signedProfile: edges[0])
        right = .init(signedProfile: edges[1])
        bottom = .init(signedProfile: edges[2])
        left = .init(signedProfile: edges[3])
    }
}
