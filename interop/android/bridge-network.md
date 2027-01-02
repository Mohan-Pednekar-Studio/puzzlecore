# Shared Android Bridge Network adapter

This standalone Java 8 / Android framework adapter consumes only the dedicated
`BridgeNetworkWireV1` JNI transport. It does not add a product family, catalogue,
timer, scoring, account, provider, app storage implementation, or release
configuration. Existing catalogue and pins stay unchanged. The Swift shared
engine alone generates, validates and admits accepted inputs, evaluates
crossings, direct conflicts and completion. The Java client verifies canonical
literal row-major island IDs, horizontal-then-vertical nearest-neighbour edge
identity, exact accepted history and bounded projections. It never computes a
solution or reruns move legality.

The native board is a noninteractive geometric overview: single/double counts
use distinct lines, and absent candidates remain visible; island clues are
drawn and listed with accessible labels. Previous/Next bridge controls visit
every literal candidate in order, with selected endpoints and count stated
explicitly. Separate Clear/Single/Double buttons are enabled only for the actual
engine's legalCounts; unchanged counts are never a write. The selected candidate
and actual direct conflicts are visible without dependence on color alone.
Vertical native controls use minimum 48dp touch sizes in compact/enlarged-text
layouts; the overview cannot have overlapping actionable bridge hit targets.
Consumer injects localizable labels, palette, worker executor and restart
confirmation. A UI-owner work gate retains an outstanding worker ticket across
detach/reattach, never renders a stale attachment, and defers authoritative
recovery until that ticket completes. An executor that reorders queued work
cannot race old open/generate with a new recovery. Each restart dialog also
has a unique UI confirmation identity; late/duplicate cancel or confirm
callbacks cannot accept a newer dialog or survive detach. Actual Android device/TalkBack/rendered-window validation remains
required; host Java compile is not such evidence.

Controller scope is explicit immutable product/slot/occurrence, not part of the
neutral engine wire. Consumer Store must atomically compare exact scope, opaque
never-reused revision (even across empty/history ABA), and prior input-only
record, then return the actual durable fresh observation. A stale null outcome,
wrong scope, incorrect acknowledged record, unknown exception or concurrent
successor fences the controller until fresh authoritative observation/replay.
No unacknowledged candidate is displayed or blindly retried. A corrupt or wrong
identity record is never overwritten; the view's requested puzzle cannot replace
existing progress. The controller is serialized and rejects synchronous reentry;
no consumer database or cross-device implementation is claimed.

Host fixture compilation includes the protected JNI class, existing shared JSON
parser, new client/controller and witness. The witness runs pure bounds/immutability
checks even without loading native libraries (`--pure`); normal mode requires real
native C ABI and JNI library, exercises both seed-42 calibrated bands, literal
0/1/2 moves, no-op/undo/confirmed restart, actual replay and terminal solve,
max UInt64 / full 4096 actions, and intentionally corrupted actual responses.
The deterministic lifecycle model also tests delayed open across detach/reattach,
blocking competing recovery and confirming one actual JNI generation + fresh
replay. The in-memory Store exercises scope, CAS, stale revision/ABA and ambiguous-ack
controller behavior only, not actual durable device storage. No Android APK or
device claim. Run it using the same Java/native build method as
[the Clue Loop host witness](clue-loop.md) but use
`com.mohanpednekar.puzzlemechanics.bridgenetwork.BridgeNetworkNativeWitness`.

This source is independent of product admission. Every consumer must review
its actual atomic store and visible normal UI/device interaction, and keep
the cross-platform same-family cohort gate. Never activate a single-platform
catalogue entry because this source or host test passed.
