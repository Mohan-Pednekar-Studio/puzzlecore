# Neutral clue-loop fence: first recipe

This is a standalone PuzzleMechanics source slice for #65, not a product
admission. The existing regional dot-grid spanning-tree loop and literal maze
contracts remain unchanged. Their topology informed this edge model, but the
new rule is a different mechanic: cell-side counts and exactly one simple
grid-edge cycle. Recipe 1 is deliberately compact (3 × 3 cells, 16 row-major
vertices, 24 literal edges: horizontal row-major then vertical row-major).
Cell IDs are row-major; each cell exposes its four edge IDs clockwise from top.
The consumer derives lattice coordinates from vertex IDs, not visual inference.

The independent exact solver enumerates all 511 nonempty sets of enclosed
unit cells, XORing cell-boundary masks to remove internal edges. Every simple
rectilinear grid cycle encloses such a set; degree and connectivity validation
rejects empty, branched, corner-touching or disjoint cycles. Generation accepts
only exactly one candidate matching clues and fixed edge marks. It uses a
separate SplitMix64 domain with a bounded 256 candidate search; unsupported or
exhausted requests return nil, not a substitute puzzle. Recipe 1 has only two
qualified logical reasoning categories: Beginner uses local clue counts,
vertex degree zero/two and terminal-cycle closure; Easy requires direct intersection of overlapping clue/vertex
cardinality constraints (depth zero) plus the same sound propagation and must not be
solvable to completion by the Beginner strategy. Both categories require an exact
unique solution. No larger-size or deeper band is implied; no human empirical
difficulty rating is claimed.

The input reducer accepts explicit unset/excluded/selected edge marks, preserves
givens, rejects no-op/invalid indices and post-completion changes, supports undo
and restart, and stores only seed, recipe version, difficulty and input history.
Completion is actual clue and cycle validation, not equality to a stored answer.
Unused edges may remain unset on completion. Geometry, input and record types
are neutral; no answer vector is exposed in the public puzzle.

Follow-up: additive C/JNI/WASM contract only after review of the existing wire
version policy, then shared projection-driven native and web controls with
visible keyboard, focus, Crown, touch and pointer interactions, high-contrast
distinct marks/labels, and actual all-platform parity evidence. No capability
descriptor/catalog, consumer pin, product availability, calendar or competitive
admission, legal clearance, signed native proof or deployment is implied.
