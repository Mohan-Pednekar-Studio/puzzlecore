# Optional local-practice IndexedDB compare-and-set adapter (source/proof fixture)

`openIndexedPracticeCAS({databaseName, scope, identity})` is a standalone,
dependency-free browser adapter. The consumer chooses an origin-local database
name and exact scope `{product,slot,occurrence}`. Identity is a nonempty flat
map of strings or safe integer values, and is fixed per scope. Caller scope,
identity and commit envelopes are captured from exact own-data descriptors
before validation; accessors and non-plain prototypes are rejected. Records include
canonical JSON input history, an immutable random generation token and a
strictly increasing positive UInt64 revision encoded as a decimal string.
No progress or occurrence data leaves the origin. No game-specific policy,
provider, catalogue, pin, application route, or deployment is included.

The adapter observes the exact stored record in a completed readonly
transaction; absent storage means empty history, absent revision. Create
a new controller using the observed history and the adapter's commit callback.
For example, once a product separately admits a neutral worker:

```js
const storage = await openIndexedPracticeCAS({databaseName, scope, identity});
const controller = createClueLoopController({
  request: dedicatedWorkerRequest, identity, occurrence: scope.occurrence,
  history: storage.history, commit: args => storage.commit(args)
});
```

A write opens one IndexedDB `readwrite` transaction for the record store with
the `strict` durability hint. In the get success callback, synchronously compare
the observed generation, revision, identity and exact canonical previous
history with the current stored record. Only a match can enqueue put, in that
same transaction, at the next revision. A successful put request alone is not
acknowledgment. Resolve `true` only on transaction complete; resolve `false`
only after a completed transaction that observed a conflict and issued no put.
Other exceptions/abort/unknown outcomes reject. Strict durability is requested
and checked; unsupported browsers fail closed instead of quietly downgrading.
It is a user-agent durability hint, not a guarantee against all hardware loss.

Overlapping readwrite transactions targeting the same object store serialize
under IndexedDB. Reverting input history does not decrement/reset the revision;
no deletion or reset-to-absent operation is exposed. A new record has a random
generation token, preventing an old known record from matching another
incarnation with the same numeric revision. External user/site data deletion,
browser eviction, malicious scripts, and cross-origin/device sync are outside
this local contract. Do not infer a permanent cloud backup or tamper-proof
server authority. The adapter also fences on version change/close.

Both a confirmed conflict and an unknown result permanently fence the instance.
Overlapping calls on the same adapter also permanently fence it: the older
in-flight transaction still returns its genuine outcome and acknowledged record,
but no later transaction can be started from that instance.
Do not retry on an old observation, even if input history becomes identical
again. Observe the authoritative storage anew and create a fresh adapter and
controller. Scope identity mismatch or malformed storage fails closed; do not
silently create a replacement. Acknowledged record history is the only durable
input; the neutral engine still determines gameplay legality and replay.

Normative reference: [Indexed Database API, transaction modes and durability](https://www.w3.org/TR/IndexedDB/).

## Genuine browser proof required

The independent browser test uses one real Chromium context with same-origin
separate tabs, actual neutral native Swift C engine responses and real
IndexedDB. It performs visible mark/undo/reopen actions demonstrating:
two tabs observe absent, one writes and undoes to the same input history,
the stale tab cannot write; fresh authoritative reopen can; an actual
commit followed by deliberately lost acknowledgment displays unknown/fenced,
and reload reveals the committed mark. Two simultaneous visible first writes also
produce exactly one revision-1 winner and one fenced loser. It also checks independent slot
identity and scope mismatch. Separate real-browser storage API adversarial
probes verify changing scope/identity accessors are never invoked, invalid
prototypes are rejected before any record creation, and same-instance overlap
fences further writes while preserving the first real acknowledgment for fresh
reopen. The ordinary UI scenarios never bypass player controls. Raw IndexedDB inspection
is read-only; adversarial writes go through the actual storage adapter API,
not a raw injected database write or hidden gameplay control.

Run from PuzzleCore root in an environment with existing Playwright and a
real Chromium executable, after building the exact engine and setting
`PUZZLECORE_HOST_LIBRARY` as documented for the ClueLoop adapter:

```sh
node --test web/storage/tests/indexeddb-browser.test.mjs
```

No fake IndexedDB implementation is a substitute for this test. The fixture
passed on a real Chromium 156.0.8078.159 (checksummed official Debian13
headless shell and matching common resources), forwarding to the actual
Swift6.0.3 native C ABI on localhost. The separate shared renderer browser
fixture also passed both exact breakpoint observations: 320px viewport / 304px
compact board, 324px viewport / 308px direct board, with visible normal controls.
This proves actual local-browser persistence and renderer behavior, not a
browser-WASM worker. Actual production persistence policy, real WASM adapter
and cross-platform admission remain separately gated.
