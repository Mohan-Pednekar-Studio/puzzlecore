# Neutral practice capability inventory (schema 1)

The platform-parity epic is [#44](https://github.com/Mohan-Pednekar-Studio/puzzlecore/issues/44); the exact initial [coverage baseline](PLATFORM_PARITY_BASELINE.md) records the source gaps.
This is the engine-owned metadata boundary, not a released catalog or a
statement that a platform has a suitable renderer. Product-specific selections,
names, tutorials, unlocks and distribution remain consumer policy.

`PracticeCapabilities.snapshot()` enumerates every current `PuzzleKind`
and independent practice family. Classic bands come from
`CalibratedPuzzleGenerator.availableDifficulties`; independent boards use
their original generators' qualified bands. Its stable IDs use existing
mechanical kind or independent practice family raw values. Older transport
aliases such as binaryPuzzle and dots are only route metadata; no saved ID is
renamed. Routes report their actual wire schema, recipe, admitted on-demand
bands and input field. In particular, an empty route list does not mean a
mechanic is absent from Swift, and a qualified band does not promise it is
currently admitted by the bounded wire. The renderer enum describes the
mechanical presentation primitive; it does not certify any UI.

`encodedJSON()` returns deterministic sorted-key UTF-8 data with schemaVersion
and canonical-ID-sorted families. There are no seeds, boards, answers, player
data or product IDs. The request-free C ABI `practice_capabilities_v1_read(response, capacity, count)`
and JNI `PuzzleMechanicsNative.readPracticeCapabilitiesV1()` expose these exact
bytes with caller-owned/independently returned buffers, the existing 64 KiB
response bound, capacity negotiation and no partial writes. Existing C/JNI
symbols and old board response schemas remain intact. The next web bridge and
consumer parity checker must read this same data, not duplicate a platform list.

Existing scope and safety:
- V1's existing two-band/recipe-1 admission remains exactly the same, now
  expressed once and used by both admission and the descriptor.
- V2's existing admission and wire bytes remain unchanged; its own
  supportedDifficulties and recipeVersion are referenced directly.
- The catalog reflects actual neutral source; app-local Mine Logic not yet
  extracted is not advertised. No new public profile is enabled.
- No explicit Watch, TV, Android or other platform eligibility exceptions
  are established here, and no new runtime service or dependency is added.

Test with `swift test -c release --filter PracticeCapabilitiesTests` and the
full existing deterministic generator, C and JNI tests. Cross-platform
parity is not achieved until each app consumes the same pinned mechanics
and its renderer/action coverage and visible behavior have been verified.

Four shared mark-grid practice routes (nonogram, queens, lightUp and
loneNumbers) use the existing calibrated generators and outcome/constraint
logic. Their optional markGrid response exposes only public clues, fixed
geometry, input-derived conflict and lighting indices, and completion. Zero
and nil both mean an unmarked cell for completion (unlike Binary Puzzle,
where an explicit zero is required). Prior numeric and tactical responses
omit markGrid and keep their existing wire bytes. These are engine routes,
not evidence that a client has implemented a renderer. Accepted immutable
recipes use the existing bounded native memo for responsive edits; WASI
retains pure deterministic replay. Player inputs and outcomes are never cached.

Six move-board families use one input history contract: pegSolitaire,
sowing, storehouseSowing, towerOfHanoi, waterJugs and slidingTiles.
The renderer sees accepted seed, immutable visible starting layout and
public goal (target hole/peg or the printed jug amounts where applicable),
current entries, legal moves, move budget and terminal/stuck state.
The neutral MoveRules and BoardOutcome enforce all moves, terminal states
and limits; no winning move sequence is sent. Old response types omit
moveBoard. Sliding Tiles remains a product-controlled preview unless the
product manifest explicitly releases it on every supported platform.

The existing numeric routes now admit the additional eighteen qualified bands
for Magic Square, Knight's Tour, Binary Puzzle, Futoshiki, Skyscrapers, Cage
Math, Sum Cages, Jigsaw Sudoku and Dots. No generator or seed changes; rare
expert Knight's Tour still requires an accepted prewarmed recipe when the
bounded generator misses. Older accepted inputs, shape bounds and response
schemas are preserved. For new higher Cage Math bands, real four-or-more-cell
cages are allowed within the bounded board size; the same size guard is used
by its count-only Check contract. Native replay memoizes only immutable
accepted puzzles and never player entries or outcomes.

Five further already-qualified regional bands are available through V2:
Pandiagonal medium/hard, Hunt Graph medium, Relay Sowing medium and Mill
Placement medium. The older V1 public route retains exactly its original
two-band acceptance; the shared private implementation accepts the existing
qualified generator bands only when called by V2. Existing V2 tactical wire
now allows the real third turn in Medium, rejects a fourth and uses the same
deterministic defender/session. The capability inventory reports both wire
routes against one family ID, never two puzzle implementations.

Map colouring, Shape Fit and Maze use one spatial response type across all six
qualified bands. Public region IDs and colour symbols, normalized canonical
relative piece coordinates (never solved positions), and maze opening masks
and exterior entries/exits are engine-owned. Map and Shape Fit accept bounded
cell entries. Maze accepts a flat inputs vector of adjacent endpoint pairs
(maximum 510 integers for the largest 16×16 perfect maze); reverse orientation
is equivalent, duplicate/blocked edges are rejected and only the actual drawn
edge set determines completion. No answer path or piece-placement solution
crosses the interface. The three routes do not add any renderer eligibility.

### Spatial player input (additive V2 commands)

Map and shape controls can use the same engine decisions on native platforms.
For `mapColouring`, send `entries` (current exact vector) together with
`inputs: [cell, colour]`; colour 0 clears the whole unlocked region. The
engine returns `spatial.editedEntries` and updated conflicts/completion.
Malformed, unchanged, and given-region edits are rejected.

For `shapeFit`, `spatial.pieceOrientations` lists public normalized
orientations in stable order, per piece. With current `entries`, submit
`inputs: [piece, orientationIndex, anchor]` (piece 1-based, orientation and
anchor 0-based). Anchor -1 queries legal anchors in the current board
without editing; `[piece, -1, -1]` removes the whole piece. An accepted
placement returns the edited entries and legal anchors for the selected
orientation. The engine rejects partial/corrupt starting pieces, overlap,
outside cells, impossible orientation, unchanged and completed edits.
Geometry contains only the public piece shapes, board outline and current
input; never a piece's accepted solution position. Ordinary evaluate on
entries alone remains available for legacy painters. Maze remains the
existing literal-edge input contract.

Swift renderers use `SpatialInput` directly, and Java/JNI and WASM clients
can call these same primitives through the existing V2 ABI. No separate
placement solver or answer is needed. The C smoke can exercise public
accepted boards without Swift/Android UI or a private solution:
`python tools/spatial-input-c-smoke.py /path/to/libPuzzleMechanicsC.so`.

Mine Logic adds two mechanically qualified preview bands through the existing
mark-grid V2 input route. It publishes only actual visible numbers, fixed
cells, player-mark conflicts and completion; the solution and logical
deduction state stay internal. Product admission remains separate (no public
release implied). The historical seed generator and calibrated recipe remain
compatible with the original product implementation.
Exercise both exact Mine Logic bands against the built C library:
`python tools/mine-logic-c-smoke.py /path/to/libPuzzleMechanicsC.so`.
The standard C/JNI smoke also compares both real generation/replay byte
fixtures against the same engine.
