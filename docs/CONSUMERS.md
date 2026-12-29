# Two products, one engine

## Product boundaries

| | PentaStellar | PanchaTarka |
|---|---|---|
| Audience | Global | India-focused, available worldwide |
| Identity | Cosmic puzzle discovery | Indian reasoning and cultural heritage |
| Catalog | Broad international catalog, including selected Indian puzzles | Rich Indian puzzle traditions and curated new puzzle families |
| Presentation | Current SuTark cosmic experience evolves here | Independent visual system, narrative and progression |
| Distribution | iOS and Android | iOS and Android |
| Cross-promotion | Optional in-game other-games listing | Optional in-game other-games listing |

No region lock, automatic redirection, blocking prompt, paid advantage, or intrusive cross-promotion. The apps must each provide substantive, distinctive experiences; branding alone is not enough for platform review. Review Apple's guideline 4.3 and Google Play's repetitive-content policy before submission. Neither product is approved for external release by this scaffold.

## Extraction phases

1. Preserve the complete original package at the pinned source revision; establish standalone Linux tests and immutable provenance. The legacy package includes product-specific store/pack/Game Center catalogs, progression policies, and persistence contracts. It is intentionally not yet a distributable neutral engine.
2. Move puzzle definitions, generators, solvers, validation, calibrated difficulty, deterministic seed handling, and generic sessions into the shared core. Keep original generator versions and fingerprints stable.
3. Separate consumer-specific catalogs, progression, cosmetic assets, rewards, store and provider IDs, saves, cloud containers and entitlement policy. Never share a commerce or account namespace across games.
4. Both game repositories adopt an exact, reviewed engine revision (not a floating branch). Private repository credentials are scoped read-only to PuzzleCore; no credentials in git. Engine CI validates package tests and compatibility; each app independently validates its actual UI and signed builds through the existing serialized release process.
5. Migrate the existing SuTark app into PentaStellar only after independently verified identity mapping and native regression coverage. PanchaTarka starts from separate product UI and content scaffolding, not a copy of the current app binary. Separate app/store records, signing, legal clearance and public distribution require their normal approvals.

Existing SuTark and TENS pipelines, published records, save data, feature gates and active CI builds remain untouched. Do not install the extraction baseline as a live dependency until the boundary and compatibility work is complete.

## Provenance

Exact source: https://github.com/mohanpednekar/sutark/tree/e288cdccb27cbf6f63be8ab7e564700ca37c6d7a/PuzzleCore

## First boundary slice

The inventory in [engine-boundary.json](engine-boundary.json) separates 32 candidate
mechanics sources from three mixed contracts and the consumer/runtime adapters.
A local lexical audit flags new/unclassified files and direct references from
mechanics candidates into non-mechanics declarations:

```sh
python3 tools/check-engine-boundary.py
python3 tools/test-engine-boundary.py
```

This is intentionally not a compiler, sandbox, or license audit. The candidate
sources still temporarily depend on `Model.swift` (stable identifiers and board
types are mixed with consumer-facing names, locale policy and attribution).
The remaining engine-side blocker is to separate these presentation policies
without changing the persisted raw values, generator versions or recipes.
`GameSession.swift` currently depends on daily, pack, expedition and league
policy, and `Hints.swift` depends on that session. They remain mixed, not shared
neutral contracts. The first source refactor moves the exact 8/9-disc Hanoi solver
out of weekly league generation and relocates Watch/session adapters away from
the ordinary knight, shape, light and lone-number solver files. No algorithm or
API change is intended. The compatibility target and all resources/tests remain
intact until standalone Swift checks can actually run.

Next: disentangle model presentation; create a pure mechanical target with
explicit source membership; enforce dependency direction by compilation, and
then extract generic session snapshots/hints. Only use a pinned revision in a
consumer after its real Swift and deterministic compatibility tests pass.
