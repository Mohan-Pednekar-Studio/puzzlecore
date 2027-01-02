# Local clue-loop fence transport (proposed V1)

This dedicated neutral Swift wire is not a family addition to existing
PracticeWire V1/V2 or the shared capability descriptor. It does not register
a product puzzle, enter a daily/league calendar, or change existing fixtures.
There is no platform-specific puzzle implementation here.

Every request has schemaVersion=1, family="clueLoopFence", operation.
Capabilities requires only those keys; it returns recipe version, two qualified
bands, dimensions, mark encoding and request/history/response limits.
Generate also requires recipeVersion=1, difficulty="beginner" or "easy", and
seed (exact canonical UInt64 decimal **string**, including UInt64.max, never
a JSON number or a rewritten accepted seed). The generator replays the same
seed domain and bounded qualification. Unsupported recipe/band and bounded
generation failure are distinct errors. A daily/date/occurrence, product,
account, timer, payment or entitlement is intentionally not a wire input;
consumer-owned identity and isolated saves carry those contexts separately.

Open, undo, restart and mark take history, an ordered array of accepted
compact two-integer tuples [literalEdgeID, mark]. Mark additionally takes
input (one such tuple). Wire mark values 0=unset, 1=excluded, 2=selected
are explicit and independent of Swift's internal mark raw values.
For every operation the canonical puzzle is regenerated and every historical
input validated through the same neutral reducer *before* applying a new
action. No caller-supplied board, answer, geometry or completion enters the
wire. Invalid/no-op histories and moves, malformed keys/types, duplicate keys,
fractions, signed/coercible numerics, out-of-range values and post-solve edits
are rejected. Undo is available after completion; restart requires a consumer
confirmation before replacing the durable record.

The response contains exact family/recipe/difficulty/seed, candidate accepted
history and a neutral board projection: integer row-major vertices, immutable
literal edges and four clockwise side IDs per cell; clue numbers with nulls,
fixed/current mark arrays, editable IDs, direct clue/degree contradictions,
solved and canUndo. Direct contradictions reflect only public inputs; they are
not a solution oracle or completeness claim about the partial position.
The projection is also usable directly from native Swift. Consumer renderers
derive visual scale/focus and accessible labels from these same IDs and
coordinates; they do not decide legality, difficulty or completion. The
consumer owns atomic candidate persistence; an error leaves the old save.

Recipe 1 admits at most 4096 accepted actions. Its dedicated maximum request
is 32768 bytes and response is 65536 bytes. Compact history tuples for all
4096 actions fit even with two-digit edge IDs; oversized requests fail before
parsing. The existing strict parser keeps its default 49-array-element bound;
only this dedicated wire opts into the 4096 bound, with depth/key/integer
rules unchanged. Only this dedicated wire bounds integer tokens to Int32.max
so malformed numeric schema/recipe/edge/mark fields fail identically on
64-bit native and wasm32; canonical UInt64 seeds are still quoted strings.
Old transports retain their existing integer parsing and 4096-byte limits.

The additive native ABI is clue_loop_fence_wire_v1_handle, with the existing
caller-owned status/response semantics and a dedicated 32768-byte maximum
propagated through the new JNI method handleClueLoopFenceV1 only. The old JNI
helper and request limits remain unchanged. Existing invoked C/JNI smoke
tests exercise the new symbol, exact byte parity, null/oversized requests,
all-or-nothing output and the actual maximum 4096-action history; the Android
symbol probe checks the additive exports when its existing job runs.

The independent test-only fixture in web/clue-loop/wasm-fixture calls the same
Swift handler. Build it using an available matching Swift WASI SDK, then set
PUZZLECORE_WASI_BINARY and PUZZLECORE_HOST_LIBRARY for its node parity test.
No production route, app pin or JavaScript mechanics are introduced. The
actual browser/JavaScriptKit visible-control fixture and all supported native
device renderer proofs remain separate gates. No provider permissions,
capability descriptor, catalogs, consumer pins or release have changed.
