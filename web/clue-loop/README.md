# Shared Clue Loop web board (neutral, not admitted)

This dependency-free controller, DOM renderer and CSS are optional neutral
presentation adapters. They never implement puzzle generation, solver, clues,
conflicts, legality or scoring. They render a strict version-1 projection from
the dedicated engine worker; a product must provide its actual worker and
separately admit the family across all of its supported platforms.

## Consumer boundary

Create the controller with `request(text)` returning the raw JSON string from
the dedicated ClueLoopFenceWireV1 handler, the immutable identity
(recipeVersion, difficulty and canonical decimal UInt64 seed), the product's
external occurrence key, accepted input history, and an asynchronous
`commit({occurrence,identity,previous,next})` callback. That callback must return
`true` only after a durable compare-and-swap write of the exact candidate;
`false` means a confirmed no-write conflict, and rejection/throw/nonboolean
receipt means an ambiguous write outcome. Both preserve the last acknowledged
scene and permanently fence this controller's durable actions and open.
Inspect the board if desired, but obtain the authoritative observed record
and create a new controller to continue; a possible committed write is never
represented as a confirmed failure or retried from stale history. A
consumer must use its own atomic transaction primitive (not an unprotected
cross-tab localStorage read/write). The engine request does not include
occurrence, rewards, account, commerce, timing or game policy. No save or
network behavior is assumed here.

The controller verifies exact family/recipe/schema/difficulty/seed, history
shape and exact expected history, compact canonical JSON (no duplicates), the oriented literal edge-ID/vertex/cell relationships, exact editable list,
current mark projection and immutable geometry across actions. The engine
remains the authority for accepted history, conflicts, legality and terminal
state. A candidate is replayed by the same engine before CAS, and focus-only
changes never call CAS. Failed/malformed/stale responses cannot publish a new
accepted state. Mount the renderer in an ordinary container and import its
CSS; a consumer may inject palette CSS variables without modifying mechanics.

At a 308px or wider board, direct edge buttons have nonoverlapping 44px
targets. Smaller containers show the same literal projection and visible
Previous/Next controls instead, with the same explicit Select, Exclude, Clear,
Undo and Restart buttons. Direct buttons support normal click/tap and
directional keyboard focus; mark controls work via normal keyboard/activation.
Fixed state, focus, marks and conflicts are conveyed with shape and text, not
colour alone. The visible Restart action now confirms before any engine request or CAS,
using native browser confirmation by default or the consumer's injected
`confirmRestart(snapshot)` callback. False, rejection, cancellation, destroyed
mount, or a newer controller observation (including history ABA) cannot restart
or fence progress. The direct controller `restart()` remains the literal engine
operation for already-confirmed consumer flows. Confirmation state is never
persisted or sent to the engine. Localization and additional hardware integration
remain consumer-owned.

## Independent proof (not release)

Run the existing engine C build and the test-only fixture using the checked
out revision:

```sh
swift build --product PuzzleMechanicsC
export PUZZLECORE_HOST_LIBRARY="$(pwd)/.build/debug/libPuzzleMechanicsC.so"
node --test web/clue-loop/tests/controller.test.mjs
# Optional DOM structural fixture if jsdom is already installed:
node --test web/clue-loop/tests/dom.test.mjs
# Requires an already available Playwright/Chromium test environment
# (the production controller/renderer themselves have no dependencies).
node --test web/clue-loop/tests/browser.test.mjs
```

The DOM fixture exercises normal non-board control event wiring with real C responses; it cannot prove layout, visibility or accessibility tree semantics. The optional browser fixture serves the renderer and forwards requests to
the actual native Swift C ABI on localhost, and exercises normal visible
controls including dismiss/accept of the native Restart dialog, plus a fixture-only local save/reload. It is not a compiled browser
WASM proof. For WASI, independently run the existing exact
`web/clue-loop/wasm-fixture/parity.test.mjs` with the official matching Swift
WASM SDK and both actual binaries. A product's real JavaScriptKit/worker
integration, signed native/package/device proof, cross-tab durable atomic
persistence and coordinated catalogue admission remain separate gates.
