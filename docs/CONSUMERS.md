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

The inventory in [engine-boundary.json](engine-boundary.json) separates 33 candidate
mechanics sources from two mixed contracts and the consumer/runtime adapters.
The local lexical audit flags unclassified files and direct references from
mechanics candidates into non-mechanics declarations:

```sh
python3 tools/check-engine-boundary.py
python3 tools/test-engine-boundary.py
python3 tools/check-mechanics-compile.py
```

The lexical audit is not a compiler, sandbox, or license audit. The compile probe
stages only the explicitly classified mechanical Swift files in an isolated
temporary package and exercises deterministic generation and identity. It has
no product resources, dependencies, credentials or duplicate committed source.
Use `--prepare-only` to check staging when Swift is unavailable; this does not
prove compilation. Run the full probe and the existing package test suite
before adopting an engine revision.

The first source slices move the exact 8/9-disc Hanoi solver out of weekly league
generation and relocate Watch/session adapters away from ordinary knight, shape,
light and lone-number solvers. The mechanical model retains raw IDs, codable
board definitions and generation semantics; legacy released-family lists,
localized names, branding, player copy and difficulty display names are in
compatibility extensions. The isolated compile also exposed a generic seed-text hash
previously declared in Packs.swift; its exact implementation now lives with the
other seed functions. There are no current lexical candidate-to-consumer
edges. `GameSession.swift` still directly depends on daily, pack, expedition
and league policy, and `Hints.swift` depends on that session. Both remain mixed,
not shared neutral contracts. Full package resources and public API remain
compatible in intent; the actual Swift checks have not run.

Next: confirm the isolated Swift probe, actual package tests and deterministic
replay fixtures. Then create a compiled neutral target with explicit membership
and extract generic session snapshots/hints. Only use a pinned engine revision
in a consumer after real Swift and deterministic compatibility checks pass.

## Compiled mechanics boundary

`PuzzleMechanics` is now an actual dependency-free SwiftPM product/target. Its 33
mechanics sources are physically separate; it has no product resources, purchase
IDs or provider dependencies. Existing `PuzzleCore` remains a compatibility
adapter and temporarily re-exports core types so current apps/tests can migrate
one feature at a time without a second copy of the generators. Mixed session and
hint contracts remain on the adapter side. New consumers must not depend on the
legacy wrapper merely to obtain algorithms. The standalone neutral test imports
only `PuzzleMechanics`, verifies representative deterministic identities and
Codable round trips. The existing compatibility tests must remain green before
adoption; signed-device validation is still separate.
