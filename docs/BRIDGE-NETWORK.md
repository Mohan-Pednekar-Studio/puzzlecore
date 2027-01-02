# Neutral Bridge Network (recipe 1): first source slice

Contributes to the existing #44 shared-engine parity epic and the ordered
Puzzall #196 backlog. This is a descriptive neutral working name, not a
trademark-clearance finding, geographic claim, or product admission.

Each original generated 5 × 5 lattice has 8–10 numbered islands. An edge joins
nearest visible islands horizontally or vertically; no island can be skipped.
Literal edge IDs are horizontal origin-island row-major, then vertical
origin-island row-major. An edge has zero, one or two bridges. Positive edges
may meet at an island but never cross in their interiors. A solution exactly
fills every numbered island's sum of incident bridge multiplicities and forms
one connected graph. Cycles are permitted (unlike the regional LoopTree
spanning-tree contract). A disconnected clue-satisfying collection is not a
solution. All coordinates, layouts and clues are procedurally generated
without borrowed boards.

## Deterministic qualification and bounded failure

Recipe 1 uses a dedicated SplitMix64 domain, at most 512 candidate layouts,
canonical nearest-neighbour geometry and deterministic randomized connected
noncrossing construction. The generator builds a candidate, then independently
counts ternary edge assignments from **public clues** using arithmetic
capacity and crossing pruning, finally testing exact connectivity. At most
two matches are needed; a 60,000-node budget with explicit exhaustion
distinguishes ambiguity from completed uniqueness. No answer is held in
the public puzzle.

Both difficulty bands use the same geometry and island-count range:
- Beginner: exact fixed-point lower/upper multiplicity propagation from
  local clue sums and crossing constraints.
- Easy: Beginner genuinely reaches an unfinished fixed point, then direct
  connectedness reasoning completes the unique assignment. An edge saturating
  two equally numbered endpoints (1 or 2) would isolate that pair from the
  other islands; this is excluded. A sole possible component cut bridge must
  be positive and match parity of the component's clue sum (internal
  multiplicities are counted twice), selecting exactly one or two. These
  deductions use no hypothetical move or branch.

A completed logical proof must equal the single independent exact assignment.
Proof budgets are bounded, and proof exhaustion is not a harder label. A first
experimental cut-only deduction produced zero Easy boards on roots 0–31
within 512 candidates each. The added sound isolation and parity rules resolve
that real gap; no arbitrary board-size/time grade was substituted. A compact
rectangle with four clue-2 islands is the direct connectivity witness: doubled
opposite sides satisfy degrees but are disconnected; only all single bridges
connect the graph, and local degree reasoning alone stalls. Four clue-3
islands on the same rectangle admit two connected assignments and are not
qualified.

The isolated optimized Swift source-level qualification probe used the actual
candidate implementation and existing SeededRandom, extracted unchanged
Difficulty and 60,000-budget definitions (not a full package/device build).
Roots 0–255 and UInt64.max: Beginner 257/257 accepted, 8/9/10 islands
87/89/81, 70 crossing-capable layouts; Easy 257/257 accepted,
8/9/10 islands 49/86/122, 48 crossing-capable layouts. Observed host totals
approximately 0.037s and 0.329s respectively, not a device performance claim
or human difficulty rating. No fallback or guaranteed availability for an
unmeasured seed; generation returns nil on bounded failure. Medium, Hard and
Expert remain unsupported until independently qualified, not silently
mapped to easier boards.

## Input-only shared contract

The current typed Swift puzzle and session have stable immutable recipe,
difficulty, seed, islands, literal edges and ordered accepted input history.
A move sets one literal edge to count 0/1/2; invalid edge/count, no-op,
crossing a positive bridge, exhausted history and post-completion moves
are rejected. Overfilled clues may be corrected (reported as direct public
conflicts); absence of a bridge is not a permanent exclusion note. Undo is
allowed after completion and rebuilds accepted history; restart restores
zero counts. Replay regenerates the exact puzzle and validates every
historical input. No account, timer, date, reward, hint/Check, score or
commerce is part of the neutral state. Independent UI confirmation must
precede durable restart; consumers own isolated compare-and-set persistence.

The neutral presentation projects literal geometry, current multiplicities,
per-edge permitted changes, overfilled island IDs, engine solved and undo.
A visual adapter renders 0/one/two distinctly, uses accessible coordinate
and clue labels and explicit bridge-count selection. Compact Watch/TV
focus or scroll must address the same literal IDs, never a simplified
generator or alternative solver.

Next slice: a dedicated additive `bridgeNetwork` V1 wire, matching the
existing clue-loop input-only pattern. Capabilities, generate, open, mark,
undo, restart; canonical unsigned 64-bit decimal seed **string**, recipe1,
difficulty and bounded history as compact [edgeID,count] tuples; mark has
one additional input. Project only the actual immutable accepted history
and presentation, no answer or generation internals. Start with 4096
accepted actions, 32768-byte request and 65536-byte response (at most 18
literal edges, compact history fits); strict typed/duplicate-key/overflow
checks and cross-width native/WASM integer equality. Do not change old
PracticeWire, capabilities, saved IDs, or product catalogue. C/JNI/WASM
exact parity, real platform UI and package/device proofs follow; product
pin/curation/legal checks and all-platform admission are separate.
