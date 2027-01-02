#if canImport(SwiftUI)
import SwiftUI
import PuzzleMechanics

@available(iOS 17, macOS 14, tvOS 17, watchOS 10, visionOS 1, *)
public struct BridgeNetworkBoardPalette {
    public let foreground, background, bridge, focus, conflict: Color

    public init(foreground: Color = .primary, background: Color = .gray.opacity(0.15),
                bridge: Color = .accentColor, focus: Color = .accentColor,
                conflict: Color = .red) {
        self.foreground = foreground
        self.background = background
        self.bridge = bridge
        self.focus = focus
        self.conflict = conflict
    }
}

/// Literal shared board. Consumers own record commit, restart confirmation,
/// time and all product policy; this view emits ordinary focus/action requests.
@available(iOS 17, macOS 14, tvOS 17, watchOS 10, visionOS 1, *)
@MainActor
public struct BridgeNetworkBoardView: View {
    private let state: BridgeNetworkBoardState
    private let palette: BridgeNetworkBoardPalette
    private let onAction: (BridgeNetworkBoardAction) -> Void

    public init(state: BridgeNetworkBoardState, palette: BridgeNetworkBoardPalette = .init(),
                onAction: @escaping (BridgeNetworkBoardAction) -> Void) {
        self.state = state
        self.palette = palette
        self.onAction = onAction
    }

    private var scene: BridgeNetworkPresentation { state.presentation }
    private var minimumWidth: CGFloat {
        BridgeNetworkBoardGeometry.controlSide + CGFloat(scene.size - 1) * BridgeNetworkBoardGeometry.minimumPitch
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(scene.solved ? "Network complete" : "Connect every island")
                .font(.headline).accessibilityAddTraits(.isHeader)
            GeometryReader { proxy in
                let width = max(proxy.size.width, minimumWidth)
                if let viewport = BridgeNetworkBoardGeometry.viewport(scene, width: width) {
                    if proxy.size.width < minimumWidth {
                        ScrollView(.horizontal) {
                            board(viewport, direct: false)
                                .frame(width: width, height: width)
                        }
                    } else {
                        board(viewport, direct: BridgeNetworkBoardGeometry.supportsDirectControls(scene, viewport: viewport))
                    }
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(minHeight: minimumWidth)
            .frame(maxWidth: 500)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Bridge network board")

            Text(edgeLabel(state.focusedEdgeID)).font(.subheadline)
                .accessibilityLabel("Selected \(edgeLabel(state.focusedEdgeID))")

            // Native buttons support normal touch, keyboard/focus, Switch
            // Control and TV remote selection even when direct targets cross.
            ViewThatFits(in: .horizontal) {
                HStack { focusControls }
                VStack(alignment: .leading) { focusControls }
            }
            .buttonStyle(.bordered)
            ViewThatFits(in: .horizontal) {
                HStack { countControls }
                VStack(alignment: .leading) { countControls }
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

    @ViewBuilder private var focusControls: some View {
        Button { onAction(.stepFocus(-1)) } label: {
            minimumControlLabel(Label("Previous", systemImage: "chevron.left"))
        }
        .disabled(state.focusedEdgeID == scene.edges.first?.id)
        Button { onAction(.stepFocus(1)) } label: {
            minimumControlLabel(Label("Next", systemImage: "chevron.right"))
        }
        .disabled(state.focusedEdgeID == scene.edges.last?.id)
    }

    @ViewBuilder private var countControls: some View {
        countButton("Clear", symbol: "xmark", count: 0)
        countButton("Single", symbol: "minus", count: 1)
        countButton("Double", symbol: "equal", count: 2)
    }

    @ViewBuilder private var historyControls: some View {
        Button { onAction(.undo) } label: { minimumControlLabel(Text("Undo")) }
            .disabled(!scene.canUndo)
        Button { onAction(.restart) } label: { minimumControlLabel(Text("Restart")) }
            .disabled(!scene.canUndo)
    }

    private func countButton(_ title: String, symbol: String, count: Int) -> some View {
        Button { onAction(.setCount(count)) } label: {
            minimumControlLabel(Label(title, systemImage: symbol))
        }
        .disabled(!state.legalCounts.contains(count))
        .accessibilityAddTraits(state.focusedCount == count ? .isSelected : [])
    }

    private func minimumControlLabel<Content: View>(_ label: Content) -> some View {
        label.frame(minWidth: BridgeNetworkBoardGeometry.controlSide,
                    minHeight: BridgeNetworkBoardGeometry.controlSide)
             .contentShape(Rectangle())
    }

    private func board(_ viewport: BridgeNetworkBoardViewport, direct: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            let selected = state.focusedEdge
            let selectedA = viewport.point(BridgeNetworkBoardGeometry.point(scene.islands[selected.from]))
            let selectedB = viewport.point(BridgeNetworkBoardGeometry.point(scene.islands[selected.to]))
            segment(selectedA, selectedB, offset: 0).stroke(palette.focus.opacity(0.35), lineWidth: 10)
                .accessibilityHidden(true).allowsHitTesting(false)
            ForEach(scene.edges, id: \.id) { edge in
                let a = viewport.point(BridgeNetworkBoardGeometry.point(scene.islands[edge.from]))
                let b = viewport.point(BridgeNetworkBoardGeometry.point(scene.islands[edge.to]))
                let count = scene.counts[edge.id]
                if count == 2 {
                    ForEach([-3.0, 3.0], id: \.self) { offset in
                        segment(a, b, offset: CGFloat(offset)).stroke(palette.bridge, lineWidth: 2)
                            .accessibilityHidden(true).allowsHitTesting(false)
                    }
                } else {
                    segment(a, b, offset: 0).stroke(count == 1 ? palette.bridge : palette.foreground.opacity(0.45),
                        style: StrokeStyle(lineWidth: count == 1 ? 3 : 1, dash: count == 0 ? [3, 4] : []))
                        .accessibilityHidden(true).allowsHitTesting(false)
                }
            }
            // The focused orientation remains distinct even where two
            // candidate midpoints coincide; endpoints are highlighted too.
            ForEach(scene.islands, id: \.id) { island in
                let conflict = scene.islandConflicts.contains(island.id)
                let endpoint = island.id == state.focusedEdge.from || island.id == state.focusedEdge.to
                ZStack {
                    Circle().fill(palette.background)
                    Circle().strokeBorder(conflict ? palette.conflict : (endpoint ? palette.focus : palette.foreground),
                                          lineWidth: conflict || endpoint ? 2 : 1)
                    Text(island.clue, format: .number)
                        .font(.system(size: 12, weight: .bold).monospacedDigit())
                        .foregroundStyle(conflict ? palette.conflict : palette.foreground)
                    if conflict {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(palette.conflict)
                            .offset(x: 7, y: -7)
                    }
                }
                .frame(width: BridgeNetworkBoardGeometry.clueSide, height: BridgeNetworkBoardGeometry.clueSide)
                .position(viewport.point(BridgeNetworkBoardGeometry.point(island)))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(islandLabel(island))
                .allowsHitTesting(false)
            }
            if direct {
                ForEach(scene.edges, id: \.id) { edge in
                    Button { onAction(.focus(edge.id)) } label: {
                        Circle().stroke(edge.id == state.focusedEdgeID ? palette.focus : palette.foreground.opacity(0.5),
                                        lineWidth: edge.id == state.focusedEdgeID ? 2 : 1)
                            .frame(width: 14, height: 14)
                            .frame(width: BridgeNetworkBoardGeometry.controlSide, height: BridgeNetworkBoardGeometry.controlSide)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .position(viewport.point(BridgeNetworkBoardGeometry.midpoint(of: edge, in: scene)))
                    .accessibilityLabel(edgeLabel(edge.id))
                    .accessibilityAddTraits(edge.id == state.focusedEdgeID ? .isSelected : [])
                }
            }
        }
    }

    private func segment(_ a: CGPoint, _ b: CGPoint, offset: CGFloat) -> Path {
        let horizontal = a.y == b.y
        let shift = horizontal ? CGPoint(x: 0, y: offset) : CGPoint(x: offset, y: 0)
        // Clip to the island disk, not through the printed clue. Canonical
        // nearest-neighbour endpoints always run left-to-right/top-to-bottom.
        let radius = BridgeNetworkBoardGeometry.clueSide / 2
        let inset = horizontal ? CGPoint(x: radius, y: 0) : CGPoint(x: 0, y: radius)
        return Path { path in
            path.move(to: CGPoint(x: a.x + shift.x + inset.x, y: a.y + shift.y + inset.y))
            path.addLine(to: CGPoint(x: b.x + shift.x - inset.x, y: b.y + shift.y - inset.y))
        }
    }

    private func islandLabel(_ island: BridgeNetworkIsland) -> String {
        let conflict = scene.islandConflicts.contains(island.id) ? ", too many bridges" : ""
        return "Island row \(island.row + 1), column \(island.column + 1): \(island.clue)\(conflict)"
    }

    private func edgeLabel(_ id: Int) -> String {
        let edge = scene.edges[id], a = scene.islands[edge.from], b = scene.islands[edge.to]
        let orientation = a.row == b.row ? "Horizontal" : "Vertical"
        let count = scene.counts[id]
        return "\(orientation) bridge, row \(a.row + 1), column \(a.column + 1) to row \(b.row + 1), column \(b.column + 1): \(count) \(count == 1 ? "bridge" : "bridges")"
    }
}
#endif
