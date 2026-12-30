# Pandiagonal normal square: mechanics candidate

The neutral candidate implements 4 × 4 normal pandiagonal magic squares. Use 1–16 exactly once; each row, column and all eight cyclic diagonals in both directions total 34. The board's sum constraint is not the ordinary magic-square rule: ordinary solutions need not satisfy wrapped diagonals.

## Proof and generation

The solution universe is derived, not stored. Enumerate all distinct four-value ordered rows summing to 34, choose two disjoint rows, derive the third row from the positive cyclic diagonal differences and the last row from column sums, then validate all sixteen constraints and distinct values. This yields 384 distinct boards. Matching clues against the complete universe provides a uniqueness certificate. The deterministic portable PRNG samples clue masks and accepts only uniquely solvable boards with the requested deduction proof (bounded attempts; no unqualified fallback).

Two distinct proof classes are implemented: direct last-gap arithmetic and line-candidate sum intersection (including hidden singles). They are **not** claims about common player-facing difficulty levels. Before adding this candidate to the existing PuzzleKind registry, qualify actual reasoning across seeds against the common difficulty scale and independently verify device performance, accessibility and rule presentation.

The candidate does not change existing puzzle IDs, seeded recipes, public API, app catalogs, persistence, rewards, competition, or Android bridge. Consumer adoption requires separate review. Historical and regional display names belong to consumers, not the neutral engine. No originality or exclusive historical-origin claim is made.
