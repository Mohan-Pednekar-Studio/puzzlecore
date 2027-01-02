# Neutral Clue Loop Apple board adapter

This optional component belongs to `PuzzleBoardPresentation`, not the
mechanics target, C/JNI API, game catalogues, or consumer account and storage
systems. A fixture does not imply a supported app route.

- Supply an accepted `ClueLoopSession` as `ClueLoopBoardState`; feed explicit
  `ClueLoopBoardAction` values to `applying`. For a durable effect, persist the
  candidate's input-only record atomically under the consumer's own occurrence
  identity before publishing the new state. Do not persist ephemeral focus. An
  unchanged or rejected action does not charge or save; consumer confirmation
  may be required before applying restart. There is no timer, reward, solver,
  answer vector, automatic correction or competitive state here.
- Literal edge IDs, marks, fixed status, clues and conflicts come from the shared
  engine projection. Mark selection, exclusion and clearing are separate
  visible actions; fixed edges remain inspectable but cannot be changed.
  Undo/restart act on actual engine history.
- At a 308-point board width, 24 direct edge buttons have nonoverlapping
  44×44-point target rectangles. Wider boards fit to an injected viewport;
  narrow boards use a compact visual overview plus visible Previous/Next
  controls and the same mark controls (each with a minimum 44×44-point label hit target), not overlapping tiny targets. Place
  the view in the consumer's normal vertical scroll container where required,
  including small Watch displays and accessibility text sizes.
- Non-colour cues: selected line is solid, excluded has an X, unmarked has a
  hollow circle, fixed has a lock, focused has a marked ring, conflicting
  cells have an exclamation and conflicting junctions an extra ring.
  Direct buttons expose orientation, row, column, mark and fixed state;
  compact mode presents the same current-edge description with its visible
  navigation. Clues and conflicts have accessibility labels.
- Use the same view and candidate contract on Apple devices. Device shells may
  send discrete directional focus actions for keyboard/D-pad, or unit steps
  for Crown; the board does not subscribe to process-global input or invent
  focus from a coordinate hit. Touch and pointer use normal visible Buttons.
  Hardware focus/pinch/Crown mapping, actual Apple SDK compilation, rendered
  accessibility and screenshots/devices are separate acceptance tests, not
  proven by the host tests.
- For product admission, require the exact immutable engine and matching
  adapters on every supported target, actual visible control/restore/restart
  tests, and a separate catalogue review. Do not activate a family on one
  device before the rest, and do not repurpose the existing perimeter loop.

Linux tests cover actual engine mutations/replay, ephemeral focus, durable
candidate behavior and geometric non-overlap/compact sizing. Linux cannot
type-check SwiftUI or prove native control interaction.
