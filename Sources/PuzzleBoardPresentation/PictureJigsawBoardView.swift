#if canImport(SwiftUI) && !os(watchOS)
import SwiftUI
import CoreGraphics
import PuzzleMechanics

/// Optional, provider-neutral Apple surface. The owning app supplies a lawful
/// image fitted to the assembled aspect ratio plus descriptions of visible
/// picture content (not cell answers). The owner commits durable candidates and
/// publishes another snapshot; this view does not own game state or storage.
@available(iOS 17, macOS 14, tvOS 17, visionOS 1, *)
@MainActor
public struct PictureJigsawBoardView: View {
    private let state: PictureJigsawBoardState
    private let picture: Image
    private let pictureDescription: String
    private let pieceDescription: (PictureJigsawDrawing) -> String
    private let highlight: Color
    private let onAction: (PictureJigsawBoardAction) -> Void

    public init(state: PictureJigsawBoardState, picture: Image,
                pictureDescription: String,
                pieceDescription: @escaping (PictureJigsawDrawing) -> String,
                highlight: Color = .accentColor,
                onAction: @escaping (PictureJigsawBoardAction) -> Void) {
        self.state = state
        self.picture = picture
        self.pictureDescription = pictureDescription
        self.pieceDescription = pieceDescription
        self.highlight = highlight
        self.onAction = onAction
    }

    private var scene: PictureJigsawPresentation { state.presentation }
    private var minimumBoardWidth: CGFloat {
        CGFloat(scene.columns) * PictureJigsawControlSizing.minimumCell
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(scene.solved ? "Picture complete" : "\(scene.placed.count) / \(scene.cells.count) pieces assembled")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 18) {
                    board.frame(minWidth: max(280, minimumBoardWidth), maxWidth: 640)
                    trayAndControls.frame(minWidth: 260, maxWidth: .infinity)
                }
                VStack(alignment: .leading, spacing: 14) {
                    board
                    trayAndControls
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var board: some View {
        // Keep real cell controls comfortably tappable even in very narrow
        // resizable windows, using ordinary horizontal scrolling as fallback.
        ViewThatFits(in: .horizontal) {
            boardSurface
                .aspectRatio(CGFloat(scene.pictureWidth) / CGFloat(scene.pictureHeight), contentMode: .fit)
                .frame(minWidth: minimumBoardWidth, maxWidth: 640)
            ScrollView(.horizontal) {
                boardSurface.frame(width: minimumBoardWidth,
                                   height: minimumBoardWidth * CGFloat(scene.rows) / CGFloat(scene.columns))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Picture board: \(pictureDescription)"))
    }

    private var boardSurface: some View {
        PictureJigsawBoardSurface(scene: scene, cells: state.cells, picture: picture,
                                  pieceDescription: pieceDescription, highlight: highlight,
                                  onAction: onAction)
    }

    private var trayAndControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { controls }.fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 8) { controls }
            }
            if !scene.solved {
                Text(scene.selection == nil ? "Choose a piece" : "Choose a board space")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: PictureJigsawControlSizing.trayTile), spacing: 10)],
                          spacing: 10) {
                    ForEach(scene.tray, id: \.pieceID) { drawing in
                        Button {
                            onAction(.select(pieceID: drawing.pieceID))
                        } label: {
                            PictureJigsawTrayTile(drawing: drawing, scene: scene, picture: picture,
                                                  selected: scene.selection?.pieceID == drawing.pieceID,
                                                  highlight: highlight)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Piece \(drawing.pieceID + 1), \(pieceDescription(drawing))"))
                        .accessibilityValue(Text(PictureJigsawAccessibility.edges(drawing)))
                        .accessibilityAddTraits(scene.selection?.pieceID == drawing.pieceID ? [.isSelected] : [])
                        .accessibilityHint(Text("Select this piece"))
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text("Unplaced picture pieces"))
            }
        }
    }

    @ViewBuilder private var controls: some View {
        if !scene.solved {
            Button { onAction(.rotateClockwise) } label: {
                Label("Rotate", systemImage: "rotate.right")
                    .frame(minHeight: PictureJigsawControlSizing.minimumCell)
            }
            .disabled(!scene.canRotate)
            .buttonStyle(.bordered)

            Button { onAction(.clearSelection) } label: {
                Label("Deselect", systemImage: "xmark.circle")
                    .frame(minHeight: PictureJigsawControlSizing.minimumCell)
            }
            .disabled(scene.selection == nil)
            .buttonStyle(.bordered)
        }
        Button { onAction(.undo) } label: {
            Label("Undo", systemImage: "arrow.uturn.backward")
                .frame(minHeight: PictureJigsawControlSizing.minimumCell)
        }
        .disabled(!scene.canUndo)
        .buttonStyle(.bordered)
    }
}

private enum PictureJigsawControlSizing {
    #if os(tvOS)
    static let minimumCell: CGFloat = 64
    static let trayTile: CGFloat = 132
    #else
    static let minimumCell: CGFloat = 44
    static let trayTile: CGFloat = 94
    #endif
}

@available(iOS 17, macOS 14, tvOS 17, visionOS 1, *)
private struct PictureJigsawBoardSurface: View {
    let scene: PictureJigsawPresentation
    let cells: [PictureJigsawCellControl]
    let picture: Image
    let pieceDescription: (PictureJigsawDrawing) -> String
    let highlight: Color
    let onAction: (PictureJigsawBoardAction) -> Void

    var body: some View {
        GeometryReader { proxy in
            if let viewport = PictureJigsawViewport.board(scene, in: proxy.size) {
                ZStack(alignment: .topLeading) {
                    Canvas { context, _ in
                        for cell in cells {
                            guard let rect = viewport.cellRect(cell.id, in: scene) else { continue }
                            context.fill(Path(rect), with: .color(.secondary.opacity(0.10)))
                            context.stroke(Path(rect), with: .color(.secondary.opacity(0.5)), lineWidth: 0.8)
                        }
                        let image = context.resolve(picture)
                        for drawing in scene.placed {
                            PictureJigsawCanvas.draw(drawing, image: image, scene: scene,
                                                     viewport: viewport, in: context, outline: !scene.solved)
                        }
                    }
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)

                    // Buttons are the visible board targets, not hidden gesture
                    // overlays. A single Canvas paints every placed contour in
                    // a common coordinate space, including adjacent tab overflow.
                    ForEach(cells) { cell in
                        if let rect = viewport.cellRect(cell.id, in: scene) {
                            Button { onAction(.place(cell: cell.id)) } label: {
                                PictureJigsawCellFace(cell: cell, highlight: highlight)
                            }
                            .buttonStyle(.plain)
                            .disabled(!cell.canPlace)
                            .accessibilityLabel(Text("Row \(cell.row), column \(cell.column)"))
                            .accessibilityValue(Text(cellValue(cell)))
                            .accessibilityHint(Text(cell.canPlace ? "Place the selected piece" : ""))
                            .frame(width: rect.width, height: rect.height)
                            .position(x: rect.midX, y: rect.midY)
                        }
                    }
                }
            }
        }
    }

    private func cellValue(_ cell: PictureJigsawCellControl) -> String {
        guard let piece = cell.occupiedPieceID,
              let drawing = scene.placed.first(where: { $0.pieceID == piece }) else {
            return String(localized: "Empty")
        }
        return String(localized: "Piece \(piece + 1), \(pieceDescription(drawing))")
    }
}

@available(iOS 17, macOS 14, tvOS 17, visionOS 1, *)
private struct PictureJigsawCellFace: View {
    @Environment(\.isFocused) private var focused
    let cell: PictureJigsawCellControl
    let highlight: Color

    var body: some View {
        ZStack {
            Rectangle().fill(.clear)
            if cell.occupiedPieceID == nil {
                Image(systemName: cell.canPlace ? "plus" : "circle")
                    .font(.body)
                    .foregroundStyle(cell.canPlace ? highlight : Color.secondary)
                    .accessibilityHidden(true)
            }
            if focused && cell.canPlace {
                Rectangle().strokeBorder(highlight, lineWidth: 3)
            }
        }
        .contentShape(Rectangle())
    }
}

@available(iOS 17, macOS 14, tvOS 17, visionOS 1, *)
private struct PictureJigsawTrayTile: View {
    @Environment(\.isFocused) private var focused
    let drawing: PictureJigsawDrawing
    let scene: PictureJigsawPresentation
    let picture: Image
    let selected: Bool
    let highlight: Color

    var body: some View {
        VStack(spacing: 4) {
            Canvas { context, size in
                let inset: CGFloat = 4
                let available = CGSize(width: size.width - inset * 2, height: size.height - inset * 2)
                guard let viewport = PictureJigsawViewport.tile(drawing, in: available) else { return }
                var translated = context
                translated.translateBy(x: inset, y: inset)
                PictureJigsawCanvas.draw(drawing, image: translated.resolve(picture), scene: scene,
                                         viewport: viewport, in: translated)
            }
            .aspectRatio(1, contentMode: .fit)
            .accessibilityHidden(true)

            HStack(spacing: 3) {
                Text("Piece \(drawing.pieceID + 1)").font(.caption)
                if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(highlight) }
            }
        }
        .padding(6)
        .frame(minHeight: PictureJigsawControlSizing.minimumCell)
        .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(selected || focused ? highlight : Color.secondary.opacity(0.4),
                              lineWidth: selected || focused ? 3 : 1)
        }
        .contentShape(Rectangle())
    }
}

@available(iOS 17, macOS 14, tvOS 17, visionOS 1, *)
private enum PictureJigsawCanvas {
    static func draw(_ drawing: PictureJigsawDrawing, image: GraphicsContext.ResolvedImage,
                     scene: PictureJigsawPresentation, viewport: PictureJigsawViewport,
                     in context: GraphicsContext, outline: Bool = true) {
        let points = viewport.outline(drawing)
        guard let first = points.first else { return }
        let clip = Path { path in
            path.move(to: first)
            for point in points.dropFirst() { path.addLine(to: point) }
            path.closeSubpath()
        }
        let t = viewport.imageTransform(drawing.sourceToScene)
        var clipped = context
        clipped.clip(to: clip)
        clipped.concatenate(CGAffineTransform(a: t.a, b: t.b, c: t.c, d: t.d, tx: t.tx, ty: t.ty))
        clipped.draw(image, in: CGRect(x: 0, y: 0, width: CGFloat(scene.pictureWidth),
                                      height: CGFloat(scene.pictureHeight)))
        if outline { context.stroke(clip, with: .color(.primary.opacity(0.7)), lineWidth: 1) }
    }
}

@available(iOS 17, macOS 14, tvOS 17, visionOS 1, *)
private enum PictureJigsawAccessibility {
    static func edges(_ drawing: PictureJigsawDrawing) -> String {
        guard let edges = PictureJigsawVisibleEdges(drawing: drawing) else { return "" }
        let top = name(edges.top), right = name(edges.right)
        let bottom = name(edges.bottom), left = name(edges.left)
        return String(localized: "Top: \(top), right: \(right), bottom: \(bottom), left: \(left)")
    }

    private static func name(_ edge: PictureJigsawVisibleEdge) -> String {
        switch edge {
        case .flat: return String(localized: "Flat")
        case .tab(let profile): return String(localized: "Tab, shape \(profile)")
        case .blank(let profile): return String(localized: "Blank, shape \(profile)")
        }
    }
}
#endif
