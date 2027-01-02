# Extended practice wire

The neutral engine has two distinct families of local-practice payloads.
`PuzzleWire` retains the existing numeric/common Puzzle schema and ABI. The
new `PracticeWire` is an additive schema for families that do not conform to
that board type: pandiagonal squares, hunt graphs and loop trees. It must not
be reconstructed separately in Android/Kotlin or JavaScript; the engine
provides geometry, exact generation, legal state and validation.

The contract is local and deterministic. It receives a canonical unsigned
decimal seed, family, recipe version and common difficulty. `generate`
returns the initial board; `evaluate` starts from the same verified recipe
and replays only the player's entries, links or at most two hunter moves.
The engine never accepts a supplied solution, defender response, proof or
claimed completion. Invalid requests return an explicit error with no board.
Pandiagonal validation uses the actual rule solver; the loop outline is
returned only for an actually solved network; the hunt engine supplies
legal moves and deterministic opponent results.

All inputs are 4 KiB limited, shape and field validated, and bounded before
generation. Board topology is returned with stable indices; no product
identity, player data, billing, progression, sync, online admission or
competitive authority is included. The response has exactly one family
payload or an error. Consumers should store only the accepted recipe and
input history, not server-derived completion. All generation should be
off the UI thread. The additive C symbol `practice_wire_v1_handle` and Java `handlePractice` expose this contract through the same bounded, caller-owned buffers. The existing board symbol and method remain unchanged. The host C/JNI tests check direct fixture parity, exact unsigned seeds, schema separation and bounded errors; Android cross-link verifies both exported symbol pairs. Device execution and app packaging are still separate future proofs.


## Schema 2 input-only numeric Sudoku

The existing separate `practice_wire_v2_handle` / Java `handlePracticeV2`
contract adds the neutral `sudoku` family, recipe 2. Only the existing
proof-calibrated Beginner, Easy and Medium bands are admitted. Hard and
Expert are unsupported; the on-demand generator remains bounded to its
existing 32-candidate search and may return unavailable. The exact accepted
seed must be used for evaluation/replay, which never advances a seed.

The route is the existing classic 9×9 generator, not the independent
4×4 miniature, jigsaw Sudoku or a newly calibrated recipe. Evaluation
requires exactly 81 nullable entries; non-null entries must be integers
1 through 9, and supplied inputs cannot contain tactical moves. Shape and
digit bounds are checked before replay; locked clues and accepted puzzle
identity are then verified against the real generator. The numeric response
contains size 9, symbols 1 through 9, givens, conflicts, solved and a
Sudoku-only optional region vector: 81 row-major cells mapped to the
existing engine's 3×3 box indices 0 through 8. The optional region field is
omitted for all other numeric families, retaining their existing response
bytes. Sudoku has no target field. No answer, player state, provider data
or competitive result is exported. The unchanged rule evaluator supplies
conflicts and the existing unique solution is used internally only for
exact completion. No consumer-side solver is required.

Swift tests compare the real calibrated generation/replay and rule conflicts
across all admitted bands, including locked clues, terminal solve and
wrong shapes/unsupported bands. Existing C and JNI smoke use the same
bounded symbols to test actual Sudoku direct-C byte parity, exact accepted
seed and given-entry replay, guard buffers and malformed shape rejection.
The legacy generation/PracticeWire V1 contracts and other V2 family/recipe
semantics are unchanged. No consumer pin, game release or device claim
is made by this engine addition.

## Schema 2 input-only numeric Latin Square

The existing V2 C/JNI endpoint also accepts `family: "latinSquare"` with
`recipeVersion: 2`. It is the classical row/column Latin Square already in the
neutral calibrated generator, not a new puzzle or an alternative tactical
route. The admitted on-demand bands are **beginner** and **easy** only.
Generation returns the exact accepted seed and actual square size (5–8), the
palette `1...size`, givens, rule conflict indexes and a solved boolean. There
are no region or target fields, no solution, and no product/provider fields.

Evaluation requires the same accepted seed, recipe and band and a complete
row-major input vector including unchanged clues. Before invoking replay,
only 25, 36, 49 or 64 cells and the corresponding bounded symbols are
accepted. The regenerated puzzle determines the exact board identity and
size; arbitrary or mismatched inputs, unsupported bands, extra fields and
changed clues fail closed. Row and column conflicts and completion are the
existing neutral mechanics. All earlier V1 and V2 routes keep their existing
fields, recipes and ABI. The C/JNI smoke tests prove both admitted Latin
bands through the actual shared V2 entry point.

## Schema 2 input-only Binary Puzzle

The existing V2 endpoint also accepts `family: "binaryPuzzle"` with recipe 2,
routing to the classical neutral 0/1 grid rules already implemented by the
calibrated engine. Each complete row and column must have equal counts of
the two symbols, never more than two consecutive identical symbols, and
all complete rows and all complete columns must respectively be distinct.

Only the genuinely calibrated **beginner** and **medium** on-demand bands
are exposed here; Easy has no existing calibration, and Hard/Expert are
not admitted by this wire route. Beginner can return 6×6 or 8×8; Medium
can return 10×10 or 12×12. Generation can return unavailable; the same
bounded existing search must run off the UI thread. Evaluation never
advances the accepted seed. It takes exactly 36 or 64 nullable entries
for Beginner and 100 or 144 for Medium, rejecting wrong counts and any
non-null value outside 0 or 1 before replay. Zero is a genuine symbol,
not an empty cell; only null represents an unfilled square. Locked clues
(including zero clues) cannot be changed. Wrong recovered board identity
or geometry fails closed.

The existing numeric payload contains size, symbols [0,1], givens,
actual rule conflict indexes and solved; no region, target, solution,
product metadata or solver output is exposed. Binary input bounds are
separate from prior positive-number routes. The rule evaluator and unique
completion are unchanged; the shared C/JNI entry points retain their
existing request/response bounds and ABI. No consumer pin or release is
included.

## Schema 2 input-only Futoshiki

The existing V2 endpoint also accepts family `futoshiki` with recipe 2,
routing to the existing neutral Latin-square rules with strict adjacent
inequalities. Only calibrated beginner and easy on-demand bands are admitted.
Beginner uses 4×4 or 5×5 boards; Easy uses 5×5, 6×6 or 7×7 boards.
The bounded generator may return unavailable and must run off the UI thread.

The numeric payload adds `inequalities` only for Futoshiki, an ordered array
of engine-owned objects `{"less": i, "greater": j}` with zero-based,
orthogonally adjacent row-major indexes. The clue means cell i is smaller
than cell j. Both indexes must be in bounds; each undirected adjacent
pair occurs at most once. No caller-supplied inequality or answer is accepted.
The other fields are size, symbols 1...size, givens, actual conflict indexes
and solved; target and regions are absent. Evaluation uses the accepted seed
and exact band, a complete nullable input vector with unchanged locked clues,
and the existing engine's rule evaluator and unique completion.

Prior V1 and V2 routes omit the optional inequality field and keep their
existing inputs and response shape. The shared C/JNI signatures, bounds,
ownership and schema version remain unchanged. No consumer pin or rollout
is included.

## Schema 2 input-only Skyscrapers

Family `skyscrapers`, recipe 2, uses the existing neutral Latin-square
visibility rules and calibrated Beginner and Easy bands. The existing source
recipes bound the board to 4×4, 6×6 or 7×7 (no artificial 5×5 route).
Actual measured witnesses include Beginner 4×4 and Easy 4×4, 6×6, 7×7;
not every bounded size is promised in both bands.
As with every on-demand calibrated family, generation may return unavailable
and must execute off the UI thread.

The optional numeric fields `rowClues` and `columnClues` are engine-owned
ordered pairs, left/right per row and top/bottom per column. Each array
contains exactly size pairs with integer clue values 0...size (zero means
no clue); at least one actual clue is present. Digits are 1...size.
Only complete nullable entries at the accepted seed and exact band are
accepted on evaluation, locked givens remain immutable, and existing
rule evaluation/unique completion are used. No caller clues, answer or
other family metadata enter the request. Neither array appears on any
previous V2 family; existing V1 ABI, both C/JNI signatures, bounds and
ownership remain untouched. No consumer pin or app activation is included.

## Schema 2 input-only Dots

Family `dots`, recipe 2, exposes the neutral existing adjacent-dot Latin
square rules through calibrated Beginner and Easy transport bands only.
The existing recipes bound Beginner to 4×4 or 5×5 and Easy to 4×4, 5×5,
6×6 or 7×7. Actual measured witnesses: Beginner roots 1 and 3 (4×4,
5×5), Easy roots 66, 23, 1 and 10 (4×4, 5×5, 6×6, 7×7). Beginner
root 23 advances to accepted seed 13493201453067590443. The optional
`numeric.dotLayout` array has exactly size² row-major integers: the edge
to the right plus three times the edge below. Each edge code is 0 for
absent, 1 for consecutive, 2 for double; 1 and 2 are always represented
as consecutive. No outward-facing edges exist beyond the board. Every
interior edge is authoritative, including an absent dot. No supplied
geometry or answer is accepted in requests; locked givens, bounded
symbols, accepted seed and engine rule evaluation remain authoritative.
Other schema 2 routes omit this field. ABI bounds, signatures, ownership,
schema 1, existing recipes and consumers are unchanged. Generate off
the UI thread; generation may be unavailable. No app rollout is included.

## Schema 2 input-only Jigsaw Sudoku

Family `jigsawSudoku`, recipe 2, is the existing neutral irregular-region
number puzzle, not a picture-piece jigsaw. It exposes only calibrated
Beginner and Easy transport bands. Existing recipes bound Beginner to
6×6 and Easy to 6×6, 7×7 or 8×8. Actual witnesses include Beginner roots
1 and 3 (6×6), Easy roots 1, 9 and 37 (6×6, 7×7, 8×8); Easy root 3
advances to accepted seed 5875619267695600149. Generate off the UI thread;
generation may return unavailable.

The existing optional `numeric.regions` field now also carries exactly
size² row-major engine-owned irregular-region IDs in 0..<size. The size
regions are connected, each has exactly size cells, and symbols 1...size
must occur once in every row, column and region. No caller geometry or
solution is accepted; evaluate only complete nullable entries at the
accepted seed and exact band, with immutable givens. Existing Sudoku box
IDs and all other schema 2 responses remain unchanged. No ABI signature,
ownership, bound, recipe, consumer pin or app rollout changes.

## Schema 2 input-only Sum Cages

Family `sumCages`, recipe 2, exposes the existing neutral calibrated
Killer Sudoku rules in Beginner and Easy bands. Actual legacy sizes are
Beginner 6×6 and Easy 6×6 or 9×9; root 25 yields 9×9 Easy, and Easy root
3 advances to accepted seed 770891538066463109. Generation is off the UI
thread and may be unavailable.

The optional `numeric.regions` field contains the engine's classic
box IDs (2×3 boxes on 6×6, 3×3 boxes on 9×9). The additional optional
`numeric.cages` array contains only public `cells` (row-major indices),
`target` (the distinct-digit sum), and `operation` (always `add`). The
cages partition the grid into connected nonempty groups, each at most
size cells with a feasible sum. Rows, columns and boxes require every
symbol once; each cage requires distinct digits totalling its clue.
Requests may not supply clues, geometry or solutions. Only the accepted
seed, exact calibrated band and complete nullable entries are accepted
for evaluation, with immutable givens and real rule/terminal results.
Other V2 families omit `cages`; old response bytes, ABI and all prior
consumer pins remain unchanged. No live rollout or consumer is included.

For native Sum Cages, an internal eight-entry, thread-safe least-recently
used memo holds immutable generated puzzle recipes keyed only by family,
band and accepted seed. The caller's initial root is never treated as an
accepted replay identity. Each call still validates complete inputs,
givens and runs the existing rules; no player entries, results, or new
handles are stored. WASI retains the pure replay path. On the local Linux
release host, Easy 9×9 root 25 median ten edits fell from 0.509s to
0.000592s after generation, with 37 generate/replay/edit/error responses
bytes identical. Initial generation remains unchanged in design; this is
host timing rather than measured mobile latency.

## Schema 2 input-only Number Pyramid

Family `numberPyramid`, recipe 1, uses the existing five-row, fifteen-stone
neutral additive pyramid, Beginner and Easy only. `pyramid` is a distinct
optional response with `rows`, `maximumValue` (144), immutable apex-first
`givens`, the ten engine-owned `[top,left,right]` sum triples, sorted
`conflicts`, and `solved`. It is not a square grid or caller-supplied
geometry. Each stone above the base equals the sum of its two supports.
For evaluation use exactly 15 nullable entries (positive integers up to
144) at the returned seed and exact band; immutable givens and real rule
completion are enforced. The original deterministic generator may return
unavailable. Old V1/V2 families omit `pyramid`, and no signature, bound,
ownership, other recipe, consumer pin or app rollout changes.

## Schema 2 input-only capture-by-leaping practice

Families `pretwa`, `dashGuti`, `terhuchu`, recipe 1, expose the existing
neutral `LeapGame` solo tactics in Beginner, Easy and Medium. The distinct
`leap` response contains engine-owned draw points and rings at integer
coordinate scale 10000 (normalized square; quantization is visual only),
straight segment endpoints, player and defender stones, actual legal
`{from,to}` hops, active continuing stone when present, losing-count goal,
remaining turns and status. No hint, winning line or caller topology is
returned or accepted. Generate without moves; evaluation replays at most
27 exact typed hop objects at the accepted seed and exact band. Each object
must contain only `from` and `to`; out-of-range or nonlegal hops, continued
play after completion, and foreign input kinds are rejected. Old families
still reject the new `moves` field. Existing response bytes and ABI bounds,
ownership and signatures remain unchanged. Generate/replay off the UI thread;
no app rollout or live competition is implied.

## Schema 2 input-only Tiger Trap, Seed Capture and Ring Maze
Family `tigerTrap`, recipe 1, Beginner/Easy supports the existing neutral trap tactics. The distinct `tiger` response carries display-only scaled positions and straight segments, two tiger point IDs, count of goats at each of 25 points, actual legal goat moves, remaining turns and status. Evaluate at most one or two typed from/to moves, per band; no caller points, answer, hint or opponent history.
Family `seedCapture`, recipe 1, supports Beginner/Easy/Medium with existing twelve-pit seed-capture rules. The distinct response carries current seed counts, target, taken, legal player pits (0...5), remaining turns and real terminal state. Evaluate only bounded pit history at the accepted seed, at most one, two or three entries by band.
Family `ringMaze`, recipe 1, Beginner only (more cells would increase mechanical length rather than reasoning). The distinct maze response carries five rings of twelve sectors, entrance and centre, actual public open-neighbor graph, current trail, legal destinations and solved. Evaluation accepts a canonical current simple path excluding entrance, at most 60 unique cells, rejecting invalid or post-terminal moves and noncanonical traces. Backtracking shortens the path. Existing V1/V2 shapes, ABI bounds, ownership and signatures remain unchanged. No answers, hints, caller-supplied topology, app rollout or device claim.

## Schema 2 input-only Cage Math

Family `cageMath`, recipe 2, exposes the existing calibrated arithmetic-cage
Latin-square mechanics. Beginner uses 4×4; calibrated Easy may replay
any existing legacy source (4×4–7×7), and Medium/Hard use 5×5–7×7.
Beginner cages admit up to three cells; Easy also admits four-cell cages
from the larger legacy tiers (three nominal cells plus one folded singleton).
All shapes outside those band-specific limits fail closed. Generation can be
unavailable and must run off the UI thread.
Unlike Sum Cages, this family has no Sudoku regions and does not impose
additional distinctness across a cage. Public clues are connected,
non-overlapping cage cells, an integer target, and the existing operation
(`add`, `subtract`, `multiply`, or `divide`); subtract and divide only admit
adjacent two-cell cages, and single-cell cages display their digit.
The unchanged Latin-row/column and arithmetic rules decide conflicts.

The endpoint accepts only exact nullable player entries, matching the
accepted seed/band/recipe, with unchanged givens and digits 1…size. It
returns existing numeric fields plus cages, but no regions or answer.
Unknown input geometry or caller-supplied clues, solution, and unadmitted
bands fail closed. The internal bounded accepted-board memo avoids repeated
calibration on moves without changing the deterministic engine or replay.
No existing family, ABI or consumer pin is changed.

## Explicit local Check v1 (Cage Math)

A separate endpoint, `practice_check_v1_handle` in C,
`PuzzleMechanicsNative.handlePracticeCheckV1(byte[])` in Java/Kotlin, and
`PracticeCheckV1.handle(Data)` in Swift, uses the existing synchronous
caller-owned 4096-byte request/65536-byte response ABI. It is not an action
added to either PracticeWire v1 or v2; their existing request and response
bytes, ABI symbols and operations remain unchanged.

Only `cageMath` recipe 2 and its V2-admitted calibrated bands and dimensions
described above are supported. The accepted decimal-string seed from V2
generation/replay is required. Check validates the exact input length, allowed
symbols, locked givens and accepted recipe using the same V2 replay admission.
It compares **filled player entries** with the internally certified unique
solution, not with rule-conflict positions. Blanks and locked givens are never
counted as mistakes.

For example, a Check request has exactly these fields (entries must be the
actual accepted board's row-major input, including all locked givens):

```json
{"schemaVersion":1,"operation":"check","family":"cageMath","recipeVersion":2,"difficulty":"beginner","seed":"1","recordIdentity":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","entries":[null,null,null,null,null,null,null,null,null,null,null,null,null,null,null,null]}
```

The displayed input array above is illustrative; the engine rejects a missing
or incorrect given. `recordIdentity` is the consumer's canonical 64-character
lowercase hexadecimal durable record identity. A successful response contains
only `{"schemaVersion":1,"wrongCount":N}`, never answer digits or error indices.

A consumer that offers Remove must retain the exact preview tuple independently
and request the separate `removeWrong` operation **only after explicit player
confirmation**. The top-level request repeats the same snapshot fields
(`family`, `recipeVersion`, `difficulty`, `seed`, `recordIdentity`,
`entries`), changes `operation` to `removeWrong`, and adds `confirmed:true`
and `preview`. The nested `preview` contains exactly these six snapshot fields
and the observed integer `wrongCount`. The engine rejects a differing tuple
or count, missing/false confirmation, unsupported family/shape, unknown fields,
duplicate keys (including differently escaped equivalent keys), non-integer
number tokens and malformed input. After replay and recomputation, the success
response is exactly `{"entries":[...],"schemaVersion":1}`, containing only
the submitted inputs with wrong player entries cleared to `null`. No solution
values are supplied. Correct inputs and locked givens stay unchanged. A
zero-count confirmed request returns the same inputs.

The engine is pure and stateless. Neither a successful preview nor a Remove
response writes or replaces a save. The consumer must retain the real preview,
enforce the actual UI consent and scope, reject stale saves using atomic
same-record comparison, and commit removal as one undoable edit; Keep is no
write. The caller-supplied record identity is an equality fence, not a trusted
proof of user consent, a cryptographic receipt, or a backend concurrency
mechanism. This local practice-only interface is not suitable for authoritative
competition or anti-cheating (an arbitrary client can make repeated queries).
Exclude it from competitive routes. Untimed practice feedback and zero-cost
disclosure are consumer UI responsibilities.

Protocol rejections use the existing C success status with an error object
containing only `schemaVersion` and `error`. Check errors are
`requestTooLarge`, `invalidRequest`, `unsupportedSchema`,
`invalidInputOrUnavailable`, or `staleOrUnconfirmedPreview`; no partial preview
or removal data escapes on failure. Use a bounded off-UI-thread worker, just
as for accepted V2 replay.
