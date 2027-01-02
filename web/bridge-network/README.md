# Bridge Network web board adapter

Dependency-free neutral controller and DOM/SVG renderer for the dedicated
`bridgeNetwork` input-only wire (schema/recipe 1). Use the same engine for
every action; this module does not generate puzzles, solve crossings, assess
island conflicts or decide which counts are legal. It validates the exact
canonical row-major island geometry and nearest-neighbour edge identities,
literal input history, identity and static projection; checks the actual
engine candidate by open before invoking the consumer's durable CAS.
Canonical UInt64 seed remains quoted decimal. No game names, account,
occurrence rules, scoring, provider or product admission.

`createBridgeNetworkController({identity,occurrence,history,request,commit})`
accepts caller-owned data; request is injected actual native/WASM transport
(raw canonical JSON string), commit resolves true only after durable
compare-and-swap, false is confirmed no-write, throw or nonboolean is
unknown. Both unsuccessful outcomes permanently fence the existing controller
until fresh authoritative observation and recreation. Focus does not persist;
busy reentry is a known no-write preflight (the first transaction's outcome
remains authoritative). Consumer may use the existing neutral IndexedDB CAS
adapter for durable same-origin records or equivalent authority. Only accepted
history persists. No production worker or WASM build included.

`mountBridgeNetwork({root,controller})` + style.css displays canonical
island clues, direct engine overfill indication, literal clear/single/double
counts, selected bridge label and Undo/Restart. Direct 44 CSS px controls are
rendered only after measuring nonoverlapping actual midpoint targets and clue
disks; candidate crossings may coincide at any scale. Compact view always
has ordinary Previous/Next traversing every edge, no hidden edge buttons.
Keyboard arrows on direct visible controls and native keyboard/touch buttons
are supported. Visible Restart uses a native browser confirmation by default.
Consumers may inject `confirmRestart(snapshot) -> boolean | Promise<boolean>`
for a visible equivalent. Only exact true for the same live observation invokes
controller.restart; cancellation, dismissal, rejected confirmation, stale or
destroyed mount never invokes CAS or fences progress. Do not represent UI
cancellation as a false CAS receipt. Confirmation is serialized with visible
controls, and a new controller observation invalidates an older dialog.

Test command from repo root (existing native C library required):
```
PUZZLE_MECHANICS_C_LIB=/path/to/libPuzzleMechanicsC.so node --test web/bridge-network/tests/controller.test.mjs
PUZZLE_MECHANICS_C_LIB=/path/to/libPuzzleMechanicsC.so PLAYWRIGHT_MODULE=/path/to/playwright/index.mjs CHROMIUM_EXECUTABLE=/path/to/chromium node --test web/bridge-network/tests/browser.test.mjs
```
Host uses actual C ABI, not JavaScript mechanics. Browser fixture serves real
native wire over disposable loopback HTTP and the protected shared IndexedDB
CAS adapter; ordinary visible controls, keyboard, touch, compact viewport
and actual two-tab stale/unknown-ack reload scenarios. Local browser proof is
not actual WASM or product/device/deployment proof; no workflow added.
