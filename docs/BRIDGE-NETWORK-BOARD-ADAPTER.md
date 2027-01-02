# Bridge Network shared Apple board adapter

The optional `PuzzleBoardPresentation` target supplies a pure
`BridgeNetworkBoardState` and SwiftUI `BridgeNetworkBoardView` for the already
protected neutral Bridge Network recipe. It draws the actual canonical 5×5
island positions and nearest-neighbor oriented edges; a single/double line
represents count 1/2 and dashed line represents 0. Island clue and explicit
overfilled icon/accessible label are present-state engine projection only.
No solver, advice, product data, timer, score or provider is introduced.

Use ordinary Previous/Next controls to focus every literal edge, including
intersecting edges with exactly identical geometric midpoints. Native buttons
support normal touch/focus/keyboard selection; the state also exposes unit step
and directional geometry requests for a consumer. Direct 44-point edge buttons
are displayed only if actual hitboxes are disjoint and outside island clues;
they are not a hidden interaction on compact boards. The board uses actual
coordinates, minimum 22-point pitch, horizontal overflow for exceptionally
narrow viewports, a visible focused endpoint/count and clear/single/double
controls (each minimum 44 points, disabled according to actual legalCounts).
Undo/Restart use accepted history; the consumer can confirm restart.

The pure reducer returns a candidate and effect. Focus stays ephemeral; the
consumer must commit accepted input/restart/undo history using its own durable
authority before adopting the candidate. Same-count, invalid and crossing
moves are rejected by the existing session, terminal state retains undo.
No app imports or identity/occurrence/reward policies.

Host tests use real generated beginner/easy seed42 terminal solutions, actual
crossing/no-op and overfill, engine replay, canonical focus traversal, compact
geometry and actual equal-midpoint crossing. Apple SDK typechecking and real
device keyboard/remote/watch/touch accessibility remain separate; this is
not platform/product admission or an app feature activation.
