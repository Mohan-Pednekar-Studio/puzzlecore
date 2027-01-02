# Dedicated Android practice host (neutral, not a catalogue)

The optional Java 8 façade binds a literal `clueLoopFence` or `bridgeNetwork`
family to the existing typed JNI client/controller. It checks the actual
selected family's capabilities before exposing its typed controller and
requires the consumer's exact owner namespace, slot and occurrence. No
legacy ID/alias, generic PracticeWire dispatcher, new JNI symbol or product
admission is introduced. It does not claim the Swift registry descriptor is
available through JNI: the existing dedicated capability calls remain the
actual authority. Binding is a worker-thread operation, not an engine move,
and does not read, generate or overwrite a saved puzzle.

`DedicatedFamilyHost.bind(literalFamily, ownerNamespace, slot, occurrence,
store)` returns a host from which only the selected typed controller is
available. A Clue Loop host cannot expose the Bridge Network controller and
vice versa. The existing family-specific native views and controllers still
perform all board rendering, puzzle generation, legal actions, replay,
restart confirmation and outcomes. This façade does not translate one
family's marks into another family's bridge counts or introduce a shared
solver/reducer.

## Consumer-owned storage boundary

`Key` is an immutable **structured** owner namespace + slot + occurrence +
family. Preserve all four fields when storing; do not concatenate or omit
them. A `Record` holds its explicit literal family identity, recipe 1,
canonical difficulty/seed, and immutable accepted input pairs. The
family-specific typed DTOs validate identity, shape and bounds; the engine
still decides whether the history is actually valid. A record with the same
numeric input pairs but another family is a different record. There is no
migration or new canonical serialized save format.

The consumer implements `Store.read(Key)` and
`Store.compareAndSet(Observation expected, Record candidate)`. An
`Observation` carries the exact key, opaque durable revision and record or
explicit missing record. A CAS must compare all three, return the actual
durably committed observation with a fresh never-reused revision (including
ABA), return null only for definite conflict/no write, and throw if the
outcome is uncertain. Binding adapters reject wrong key/family/receipt,
translate only exact typed input history, and let the existing controller
verify actual acknowledgment/readback and fence ambiguous progress. They
never invent successful receipts or retry blind writes. A different requested
puzzle must still be handled by the consumer/view identity guard, not as an
overwrite of an existing isolated slot. Product durable database/atomic
transaction, actual device access, hardware inputs and adoption are
separate consumer gates.

## Standalone proof (not product release)

Build the existing neutral C ABI/JNI and compile this façade with both typed
clients/controllers and the existing bounded JSON parser. Run
`com.mohanpednekar.puzzlemechanics.dedicated.DedicatedFamilyHostWitness`
with the real native JNI library, following the same host build approach as
[Clue Loop](clue-loop.md) and [Bridge Network](bridge-network.md).
The `--pure` mode exercises literal family/scope/record validation and
invalid route rejection without any native engine. Normal mode requires the
real two selected JNI capability calls and actual generated/replayed
histories; its in-memory Store witnesses scoping, CAS/ABA, wrong receipt and
lost acknowledgment behavior only. It does not prove actual device storage,
Android APK, UI/TalkBack or product catalogue availability.
