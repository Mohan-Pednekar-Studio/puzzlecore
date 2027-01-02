#if canImport(SwiftUI)
import SwiftUI

/// One shared entry for the two already neutral board views. It dispatches
/// typed action intent only; the consumer owns confirmation, durable CAS,
/// authoritative observation, and the route's visible loading/error UI.
@available(iOS 17, macOS 14, tvOS 17, watchOS 10, visionOS 1, *)
@MainActor
public struct DedicatedPracticeBoardView: View {
    private let state: DedicatedPracticeBoardState
    private let clueLoopPalette: ClueLoopBoardPalette
    private let bridgePalette: BridgeNetworkBoardPalette
    private let onAction: (DedicatedPracticeBoardAction) -> Void

    public init(state: DedicatedPracticeBoardState,
                clueLoopPalette: ClueLoopBoardPalette = .init(),
                bridgePalette: BridgeNetworkBoardPalette = .init(),
                onAction: @escaping (DedicatedPracticeBoardAction) -> Void) {
        self.state = state
        self.clueLoopPalette = clueLoopPalette
        self.bridgePalette = bridgePalette
        self.onAction = onAction
    }

    public var body: some View {
        if let board = state.clueLoopState {
            ClueLoopBoardView(state: board, palette: clueLoopPalette) { action in
                onAction(.clueLoop(action))
            }
        } else if let board = state.bridgeNetworkState {
            BridgeNetworkBoardView(state: board, palette: bridgePalette) { action in
                onAction(.bridgeNetwork(action))
            }
        }
    }
}
#endif
