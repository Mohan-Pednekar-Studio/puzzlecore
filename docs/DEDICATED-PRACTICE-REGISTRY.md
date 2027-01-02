# Dedicated practice registry and dispatch V1

An additive neutral registry for standalone input-only practice contracts.
`DedicatedPracticeFamily` identifies exactly `clueLoopFence` and
`bridgeNetwork`; these are neither an existing `PuzzleKind` nor generic
`PracticeWire` V1/V2 family. In particular the existing perimeter
`loopTree` identity is unrelated. No legacy catalogue, record, capability
descriptor or C/JNI/WASM symbol is changed.

`DedicatedPracticeDescriptor.snapshot()` (or `encodedJSON()`) returns a
separate schema-1 inventory. Each family entry's schema, recipe, qualified
bands and bounds are read from the actual dedicated wire capability response;
the registry verifies exact identity/version and declared bound consistency.
A malformed mismatch returns no descriptor, not a partial or legacy fallback.
This is neutral mechanical availability only: it does not assert platform
renderer support or product admission. The product may narrow qualified bands;
never derive release eligibility just from engine inventory.

`DedicatedPracticeWireV1.handle(Data,expectedFamily:)` validates the
bounded strict envelope's literal family, then forwards the original raw
request and returns the raw existing response bytes unmodified. Family
operations remain distinct (`mark` vs `setCount`); wrong or unknown family,
including a legacy wire, is rejected. Consumers with known selected route
should supply `expectedFamily`. Size guard is the maximum existing dedicated
request bound, with each original handler retaining its own limits/error
semantics, including unsupported schema/recipe/difficulty; no coercion.
There is no new ABI or product worker in this slice.

`DedicatedPracticeRecord.validate(...)` creates a bounded accepted input-only
record by replaying the actual dedicated `open` operation. The strict
`decode(data, expectedFamily:)` requires exact fields family, schemaVersion,
recipeVersion, difficulty, canonical UInt64 decimal string seed, and compact
history tuples. No extra keys, duplicate keys or numeric coercion, no wrong
route/recipe/difficulty fallback, no invalid/no-op/post-solve actions.
`encodedJSON()` emits sorted compact record JSON and `openRequest()` can
replay the same accepted record. Board/presentation and hidden solution are
not persisted in the record. Accepted history and recipe are immutable.

The product supplies explicit separate product/slot/occurrence namespace,
durable generation/revision and atomic CAS, timer, ranking, rewards, profile
and presentation policy. No engine record grants authority to overwrite an
existing consumer record, and no shared legacy save ID is reassigned. For
integration, require exact shared revision and actual renderer+input coverage
for every required device/profile/band; product admission and physical/native
or worker browser proof are independent.
