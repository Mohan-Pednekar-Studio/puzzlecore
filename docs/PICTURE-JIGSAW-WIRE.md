# Picture-piece jigsaw practice, recipe 1

This is an independent local practice mechanics prototype for issue #33.
It is not Jigsaw Sudoku, sliding tiles, a historic or original-invention claim,
a product catalogue admission, or a certified competitive/daily level.
Each product must separately approve the display name and use original or
appropriately licensed image assets. Do not enable a customer-facing family
until the same engine and real visible interaction are proven on the product's
supported platforms.

## Shared challenge and geometry

The engine provides two structural practice levels: 3 × 3, nine pieces, fixed
orientation (beginner); 4 × 4, sixteen pieces, a seeded scrambled tray and
clockwise rotations (easy). The second level adds spatial orientation
reasoning as well as piece count. These are not measured human difficulty
ratings and do not claim common logical-difficulty qualification.

Each cell has complementary seeded tab and blank profiles on shared internal
edges and straight edges on the outside. The immutable integer polygon
outlines are clockwise in screen coordinates, normalized to 1000 units per
cell, closed by the renderer. Signed edge profile metadata (top/right/bottom/
left: zero flat, positive tab, negative blank) supports accessible geometric
descriptions. No platform needs to invent cut shapes or placement rules.
The consumer supplies the full image in the assembled rectangle and clips
pixels at imageOrigin + outline point; internal tabs extend into adjacent
picture cells, remaining within the full image. Rotate the clipped piece
around its nominal cell centre. The public crop origin is inherent visual
picture metadata, not a separate secret answer field; neither it nor the
local wire is an anti-cheat mechanism.

The engine creates opaque tray IDs and seeded initial quarter-turns; choose
quarter-turns relative to the initial tray pose. A placement is accepted
only for the piece's actual cell and correct upright orientation. Wrong or
duplicate drops change nothing. Undo removes the last accepted placement
while a puzzle is incomplete. Completion is terminal; a separately confirmed
consumer restart restores the same starting recipe. Selecting/rotating an
unplaced piece is temporary presentation; accepted inputs alone are durable.
Use equivalent visible drag/tap/focus controls, normal rotate and Undo, a
readable assembled picture, and an accessible alternative for captions/edges.
Native UI evidence is not part of this engine-only change.

## Versioned transport

Call PictureJigsawWireV1.handle(Data) from Swift/WASM or the additive
picture_jigsaw_wire_v1_handle C ABI and
PuzzleMechanicsNative.handlePictureJigsawV1 JNI method. Existing v1/v2
and Check schemas, seeds and capability inventory are unchanged. Each
request is a UTF-8 JSON object bounded to 4096 bytes; response max 65536.
Duplicate/unknown keys, noncanonical decimal seed strings, negative,
fractional or out-of-range placement inputs, invalid histories and
unsupported schema/recipe/level fail closed. The strict parser is reused
from the existing Check contract with the same bounds.

Every request uses schemaVersion=1 and family="pictureJigsaw". Capabilities
requires only those keys and operation="capabilities"; it returns structural
levels and unit scale. Other operations include recipeVersion=1,
difficulty="beginner" or "easy", and exact UInt64 decimal seed string.
Generate takes no history. Open, undo and restart take placements; place
takes placements and a single proposed placement. A placement is
{"pieceID":0,"cell":0,"quarterTurns":0} with row-major cell and relative
clockwise turns. Example (not necessarily a correct piece/cell pairing).
History has at most the number of pieces. Each request replays and validates
history before the action, and returns immutable public pieces and the
candidate accepted inputs, solved and canUndo, or a structured error. The
consumer owns its isolated save/atomic commit and explicit replacement
confirmation; the local-only wire has no account, timer, rewards, payments,
competition, network, provider or authoritative result.

The host tests verify complementary cuts, no self-intersections, full
picture area, seed replay, bounded valid/invalid actions, exact C/JNI
response parity and buffer ownership. The engine is deliberately not in
either product catalog or the existing practice capability inventory yet:
both complete native renderer, saved-state, physical-platform interaction
and WebAssembly consumer proofs must be added before simultaneous admission.

## Shared drawing projection (additive)

Native Swift can call `PictureJigsawPresentation.make(session:selection:)`;
JNI, C, and WASM use the same wire with `operation="presentation"`, existing
identity and `placements`, and a `selection` equal to null or an object
`{"pieceID":0,"quarterTurns":1}`. Selection is ephemeral, legal only for an
unplaced piece (or null); no durable action is performed and the previous
operation responses are byte-identical. The projection provides tray-local
and placed board-absolute polygons, source-picture-to-scene affine transforms,
bounds, oriented edges for accessible labels, exact occupancy and visible
control state. The full image is fitted into `pictureWidth × pictureHeight`
engine units. Each renderer clips to `clipOutline` and draws that same image
with `sourceToScene` (x'=a*x+c*y+tx, y'=b*x+d*y+ty) in the same engine units.
For a tray tile, fit the returned bounds in the visible tile; for a board,
use one uniform scale across all placed pieces and cells. Devices adapt
scrolling/focus/touch, not polygon clipping coordinates or rotation rules.
Send the selected relative quarter-turns and chosen row-major cell to the
existing `place` operation for validation. The renderer never decides a legal
move, and this projection does not add a game catalogue entry, assets, or
production features.
