#if canImport(SwiftUI)
import SwiftUI
import PuzzleMechanics

@available(iOS 17, macOS 14, tvOS 17, watchOS 10, visionOS 1, *)
public struct ClueLoopBoardPalette {
    public let foreground, selected, excluded, focus, conflict: Color

    public init(foreground: Color = .primary, selected: Color = .accentColor,
                excluded: Color = .secondary, focus: Color = .accentColor,
                conflict: Color = .red) {
        self.foreground = foreground
        self.selected = selected
        self.excluded = excluded
        self.focus = focus
        self.conflict = conflict
    }
}

/// A shared renderer of the neutral literal edge projection. It owns no game
/// progress, persistence, timers, scoring or provider. Consumers can request
/// restart confirmation before applying the emitted action.
@available(iOS 17, macOS 14, tvOS 17, watchOS 10, visionOS 1, *)
@MainActor
public struct ClueLoopBoardView: View {
    private let state: ClueLoopBoardState
    private let palette: ClueLoopBoardPalette
    private let onAction: (ClueLoopBoardAction) -> Void

    public init(state: ClueLoopBoardState, palette: ClueLoopBoardPalette = .init(),
                onAction: @escaping (ClueLoopBoardAction) -> Void) {
        self.state = state
        self.palette = palette
        self.onAction = onAction
    }

    private var scene: ClueLoopPresentation { state.presentation }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(scene.solved ? "Loop complete" : "Connect a single loop")
                .font(.headline).accessibilityAddTraits(.isHeader)
            GeometryReader { proxy in
                if let viewport = ClueLoopBoardGeometry.viewport(scene, width: proxy.size.width) {
                    board(viewport, direct: proxy.size.width >= ClueLoopBoardGeometry.directWidth(scene))
                }
            }
            // The first recipe is a square 3×3 board.
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: 500)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Clue loop board")

            Text(edgeLabel(state.focusedEdgeID))
                .font(.subheadline)
            HStack {
                Button { onAction(.stepFocus(-1)) } label: {
                    minimumControlLabel(Label("Previous", systemImage: "chevron.left"))
                }
                .disabled(state.focusedEdgeID == scene.edges.first?.id)
                Button { onAction(.stepFocus(1)) } label: {
                    minimumControlLabel(Label("Next", systemImage: "chevron.right"))
                }
                .disabled(state.focusedEdgeID == scene.edges.last?.id)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.bordered)

            ViewThatFits(in: .horizontal) {
                HStack { markControls }
                VStack(alignment: .leading) { markControls }
            }
            .buttonStyle(.bordered)

            ViewThatFits(in: .horizontal) {
                HStack { historyControls }
                VStack(alignment: .leading) { historyControls }
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var markControls: some View {
        markButton("Select", symbol: "minus", mark: .selected)
        markButton("Exclude", symbol: "xmark", mark: .excluded)
        markButton("Clear", symbol: "circle", mark: .unset)
    }

    @ViewBuilder private var historyControls: some View {
        Button { onAction(.undo) } label: { minimumControlLabel(Text("Undo")) }
            .disabled(!scene.canUndo)
        Button { onAction(.restart) } label: { minimumControlLabel(Text("Restart")) }
            .disabled(!scene.canUndo)
    }

    private func markButton(_ title: String, symbol: String, mark: ClueLoopWireMark) -> some View {
        Button { onAction(.mark(mark)) } label: {
            minimumControlLabel(Label(title, systemImage: symbol))
        }
        .disabled(!state.canMark || state.focusedMark == mark)
    }

    private func minimumControlLabel<Content: View>(_ label: Content) -> some View {
        label
            .frame(minWidth: ClueLoopBoardGeometry.controlSide, minHeight: ClueLoopBoardGeometry.controlSide)
            .contentShape(Rectangle())
    }

    private func board(_ viewport: ClueLoopBoardViewport, direct: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(scene.edges, id: \.id) { edge in
                let a = scene.vertices[edge.from], b = scene.vertices[edge.to]
                Path { path in
                    path.move(to: viewport.point(.init(x: CGFloat(a.x), y: CGFloat(a.y))))
                    path.addLine(to: viewport.point(.init(x: CGFloat(b.x), y: CGFloat(b.y))))
                }
                .stroke(edgeColor(edge.id), style: StrokeStyle(
                    lineWidth: scene.marks[edge.id] == .selected ? 3 : 1,
                    dash: scene.marks[edge.id] == .selected ? [] : [3, 4]))
                .accessibilityHidden(true).allowsHitTesting(false)
            }
            ForEach(scene.vertices, id: \.id) { vertex in
                let conflict = scene.vertexConflicts.contains(vertex.id)
                Circle().fill(conflict ? palette.conflict : palette.foreground)
                    .overlay {
                        if conflict { Circle().stroke(palette.conflict, lineWidth: 2).frame(width: 13, height: 13) }
                    }
                    .frame(width: 5, height: 5)
                    .position(viewport.point(.init(x: CGFloat(vertex.x), y: CGFloat(vertex.y))))
                    .accessibilityHidden(!conflict)
                    .accessibilityLabel("Conflicting junction row \(vertex.y + 1), column \(vertex.x + 1)")
                    .allowsHitTesting(false)
            }
            ForEach(scene.cells, id: \.id) { cell in
                if let clue = scene.clues[cell.id] {
                    let row = cell.id / scene.columns, column = cell.id % scene.columns
                    let conflict = scene.clueConflicts.contains(cell.id)
                    VStack(spacing: 0) {
                        Text(clue, format: .number).font(.body.monospacedDigit().bold())
                        if conflict { Image(systemName: "exclamationmark.circle").font(.caption2) }
                    }
                    .foregroundStyle(conflict ? palette.conflict : palette.foreground)
                    .position(viewport.point(.init(x: CGFloat(column) + 0.5, y: CGFloat(row) + 0.5)))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Clue row \(row + 1), column \(column + 1): \(clue)\(conflict ? ", conflict" : "")")
                    .allowsHitTesting(false)
                }
            }
            ForEach(scene.edges, id: \.id) { edge in
                let point = viewport.point(ClueLoopBoardGeometry.midpoint(of: edge, in: scene))
                if direct {
                    Button { onAction(.focus(edge.id)) } label: {
                        edgeGlyph(edge.id)
                            .frame(width: ClueLoopBoardGeometry.controlSide, height: ClueLoopBoardGeometry.controlSide)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .position(point)
                    .accessibilityLabel(edgeLabel(edge.id))
                    .accessibilityAddTraits(edge.id == state.focusedEdgeID ? .isSelected : [])
                } else {
                    edgeGlyph(edge.id).position(point)
                        .accessibilityHidden(true).allowsHitTesting(false)
                }
            }
        }
    }

    private func edgeGlyph(_ id: Int) -> some View {
        let mark = scene.marks[id], fixed = scene.fixed[id] != .unset
        let selected = id == state.focusedEdgeID
        return ZStack {
            Circle().stroke(selected ? palette.focus : .clear, lineWidth: 2)
                .frame(width: 23, height: 23)
            Image(systemName: mark == .excluded ? "xmark" : (mark == .selected ? "circle.fill" : "circle"))
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(edgeColor(id))
            if fixed {
                Image(systemName: "lock.fill").font(.system(size: 8))
                    .offset(x: 10, y: -10).foregroundStyle(palette.foreground)
            }
        }
    }

    private func edgeColor(_ id: Int) -> Color {
        switch scene.marks[id] {
        case .unset: palette.foreground
        case .excluded: palette.excluded
        case .selected: palette.selected
        }
    }

    private func edgeLabel(_ id: Int) -> String {
        let edge = scene.edges[id], a = scene.vertices[edge.from], b = scene.vertices[edge.to]
        let orientation = a.y == b.y ? "Horizontal" : "Vertical"
        let mark = switch scene.marks[id] {
        case .unset: "Unmarked"
        case .excluded: "Excluded"
        case .selected: "Selected"
        }
        let fixed = scene.fixed[id] == .unset ? "" : ", fixed"
        return "\(orientation) edge, row \(a.y + 1), column \(a.x + 1): \(mark)\(fixed)"
    }
}
#endif
