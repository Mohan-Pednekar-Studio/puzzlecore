# Shared dedicated-practice web host (neutral, not admitted)

This optional composition module uses the existing two dedicated controllers,
views, and protected IndexedDB CAS. It is not a new puzzle renderer, solver,
catalogue, WASM build or worker. The consumer supplies a real transport from
the protected `DedicatedPracticeDescriptor`, `DedicatedPracticeWireV1` and
`DedicatedPracticeRecord` in PuzzleMechanics; do not silently substitute a
JavaScript generator or legacy family.

```js
import {openDedicatedPracticeWeb} from './dedicated-practice/host.mjs';
const lifetime = new AbortController();
const mounted = await openDedicatedPracticeWeb({
  root, databaseName, scope: {product, slot, occurrence},
  identity: {family:'clueLoopFence',schemaVersion:1,recipeVersion:1,
    difficulty:'beginner',seed:'42'},
  transport: {
    describe: () => actualWorkerDescriptorJSON(),
    request: (family, text) => actualWorkerDispatchRaw(family, text),
    validateRecord: (family, text) => actualWorkerDecodeAndEncodeRecord(family, text)
  },
  signal:lifetime.signal
});
// On navigation, abort lifetime even while asynchronous setup is pending;
// mounted.destroy() is also available after mounting.
```

These are injected interfaces, not implemented worker exports. All three
return a canonical compact JSON string (or reject); record validation returns
the exact re-encoded accepted record or null/rejection, never a substituted
identity/history. Dispatch must pass expected family to the actual shared
dispatcher, preserving raw per-family wire bytes. Source packaging must stage
this module, both existing controller/view pairs and CSS, and the existing
storage module. Import both renderer styles in the consumer's normal shell.

The consumer supplies immutable product/slot/occurrence; each exact scope
holds one family/schema/recipe/difficulty/seed. Scope and identity are captured
once from own-data fields; no accessor, inherited, unknown or downgrade
selection; no cross-family reinterpretation. The engine's real registry
supplies qualified difficulties. A stored conflicting identity cannot be
silently replaced. Choose distinct scope deliberately rather than overwriting
old progress. For accepted histories, the actual registry decodes/replays and
returns byte-exact input-only record before initial open or CAS. The existing
controller separately validates the raw response, geometry, history and
candidate replay. Full family/schema remain in storage identity even though the
existing controllers use their three-field family-local recipe identity.
CAS receipt is accepted only as exact true from the protected adapter; false
or unknown fences the original controller and storage, not a rollback or a
retry. Mounted board disposal aborts future requests/writes, removes the
existing view and closes the storage; a transaction already initiated may
still commit, never assume cancellation rewinds it. Reopen from fresh authority.
The consumer must abort the route's signal on navigation (including async
mount setup) and keep each mount's root dedicated to it.

Both existing renderers own normal visible controls and confirmation. Use
their native browser confirmation default or inject the same visible callback;
cancellation is not a CAS conflict, and stale/destroyed confirmations cannot
save. The Clue Loop confirmation convergence from #80 is a prerequisite for
this same guarantee on both renderers. No hidden control, raw answer, scoring,
account/cloud authority, legacy localStorage or product admission.

`bindObservedDedicatedPractice` is the lower-level conformance seam for a
trusted already-observed storage port. It cannot verify the external port's
authority; product integration should use `openDedicatedPracticeWeb`, which
constructs protected IndexedDB for the captured exact scope/identity. The
test-only port is deliberately not an IndexedDB simulation or alternative
persistence implementation.

## Actual host proof

Build the exact checked-out engine and test-only registry executable (Linux):
```sh
swift build --product PuzzleMechanicsC
BUILD="$(swift build --show-bin-path)"
swiftc -I "$BUILD/Modules" web/dedicated-practice/tests/host.swift \
  "$BUILD"/PuzzleMechanics.build/*.o -o /tmp/puzzlecore-dedicated-host
export PUZZLECORE_DEDICATED_HOST=/tmp/puzzlecore-dedicated-host
export PUZZLECORE_HOST_LIBRARY="$BUILD/libPuzzleMechanicsC.so"
export PUZZLE_MECHANICS_C_LIB="$PUZZLECORE_HOST_LIBRARY"
node --test web/dedicated-practice/tests/host.test.mjs
# Optional existing Playwright + Chromium installation:
node --test web/dedicated-practice/tests/browser.test.mjs
```

The host fixture calls actual descriptor/dispatcher/record APIs; response
bytes also match the independently invoked native C symbols for both families
and both calibrated bands. It tests exact proposed storage keys/history, wrong
family/descriptor/record and denied receipt/disposal. The optional real
Chromium fixture uses the actual host executable via disposable loopback HTTP
and the protected IndexedDB implementation, exercising normal visible
controls, same-origin conflict and separate scope, native confirmation
cancel/accept and reload. Neither fixture establishes compiled browser WASM,
production worker wiring, signed native package/device compatibility, or
cross-platform product admission.
