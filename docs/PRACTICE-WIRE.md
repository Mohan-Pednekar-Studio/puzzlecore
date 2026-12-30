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
