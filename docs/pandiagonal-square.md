# Pandiagonal normal square: mechanics candidate

The neutral candidate implements 4 × 4 normal pandiagonal magic squares. Use 1–16 exactly once; each row, column and all eight cyclic diagonals in both directions total 34. The board's sum constraint is not the ordinary magic-square rule: ordinary solutions need not satisfy wrapped diagonals.

## Proof and generation

The solution universe is derived, not stored. Enumerate all distinct four-value ordered rows summing to 34, choose two disjoint rows, derive the third row from the positive cyclic diagonal differences and the last row from column sums, then validate all sixteen constraints and distinct values. This yields 384 distinct boards. Matching clues against the complete universe provides a uniqueness certificate. The deterministic portable PRNG samples clue masks and accepts only uniquely solvable boards with the requested deduction proof (bounded attempts; no unqualified fallback).

Two distinct proof classes are implemented: direct last-gap arithmetic and line-candidate sum intersection (including hidden singles). The existing common logical-difficulty ladder is applied to the same 16 wrapped constraints using identical direct and combined arithmetic limits. A 64-seed sample of each class qualified as beginner and easy respectively. The new practice API accepts only exactly measured boards (bounded generation, no fallback), and pins recipe version 1 for replay. The result is a deterministic engineering certificate, not empirical human playtesting; native device performance, accessibility and rule presentation remain required before consumer adoption.

The candidate does not change existing puzzle IDs, seeded recipes, existing public API, app catalogs, persistence, rewards, competition, or Android bridge. It exposes an additive PandiagonalPracticeGenerator/PandiagonalPracticePuzzle API for a future practice consumer only. Consumer adoption requires separate review. Historical and regional display names belong to consumers, not the neutral engine. No originality or exclusive historical-origin claim is made.
