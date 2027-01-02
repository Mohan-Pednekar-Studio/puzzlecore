# Bridge Network input-only wire V1

Dedicated neutral Swift entrypoint `BridgeNetworkWireV1.handle(Data) -> Data`.
Not a PracticeWire family, public catalogue admission, WASM ABI or product implementation. Uses protected BridgeNetwork recipe 1 unchanged.

All requests are UTF-8 JSON objects with exact keys: `schemaVersion:1`,
`family:"bridgeNetwork"`, and `operation`. `capabilities` has no additional
keys. Other operations require `recipeVersion:1`, `difficulty:"beginner"` or
`"easy"`, and `seed` as a canonical quoted UInt64 decimal (including 0 and
18446744073709551615). `generate` has no history; `open`, `undo`, `restart`
require `history` (compact pairs `[edgeID,count]`); `setCount` also requires
`input:[edgeID,count]`. Count is an exact integer 0 (none), 1 (single), or 2
(double). Edge ID must exist in the actually replayed puzzle; duplicate or
malformed keys/tokens, unknown fields, noncanonical seeds, and invalid history
are rejected. The same bounded strict reader rejects oversize integer tokens
on native and wasm32; no coercion or parser default changes.

Each operation regenerates the same immutable accepted seed and replays all
prior accepted input using BridgeNetworkSession; no fake state or solver in
transport. Impossible crossing or no-op/terminal/full-history moves are rejected;
undo/restart are same puzzle operations, restart clears accepted history only.
The response has exact family/schema/recipe/difficulty/seed, accepted history
and board: size 5, row-major islands (id,row,column,clue), actual nearest-neighbor
edges (id,from,to, horizontal then vertical), counts and corresponding legalCounts
arrays, overfilled islandConflicts, solved and canUndo. LegalCounts are literal
rules not recommended moves. Empty partial or disconnected boards are normal, not indicated as errors. Consumers
must persist accepted history atomically, keep own occurrence, storage, account,
time/scoring and other product policy separate.

Bounds: 4096 accepted actions, 32768 request bytes, 65536 response bytes.
Errors return only error and schemaVersion; invalid request/input,
unsupported schema/recipe/difficulty, generation unavailable, move unavailable,
and request/response too large as applicable. JSON responses sort keys.

Additive native transport: C `bridge_network_wire_v1_handle` in the existing
header and Java/Kotlin `PuzzleMechanicsNative.handleBridgeNetworkV1(byte[])`.
Both use the same independent request/response limits and existing C status and
caller-owned buffer contract. A protocol error is ordinary JSON; insufficient
capacity reports required bytes without partial writes. JNI copies input prior
to generation and returns independent response bytes. Existing symbols and
request limits are unchanged. The ordinary native smoke exercises actual C
and JNI byte equality, both fixed band witnesses, UInt64.max and full history.

A future separate WASM adapter and native/WASM parity fixture is still needed.
No product pin, catalogue or platform availability is implied.
