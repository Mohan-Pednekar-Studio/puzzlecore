# Dedicated Android SQLite storage contract (offline design)

Target the additive `DedicatedFamilyHost.Store` from protected #82. This draft has **no product caller, database migration, legacy input, workflow, native-device or release claim**. No product adoption before independent runtime proof. The pure Java codec and framework-only store are separate; the existing controller still validates the actual engine and acknowledges only its exact accepted candidate. The codec deliberately checks shape and canonical bytes, not puzzle legality.

The product passes its exact application `getNoBackupFilesDir()` and chooses fixed owner/slot/occurrence strings. This adapter requires ASCII [A-Za-z0-9._:-] fields of 1–128 chars, distinct product and slot names, and the host's two literal families. No database path derived from these fields, all values bound to SQL arguments. A single new `dedicated-practice-v1.sqlite` is app-private; no existing file read/modified, no import or deletion API. The key retains all four structured fields. Recipe remains explicit in row + record; unsupported recipe/schema throws rather than hiding a previous row in a new namespace. Generation is the persisted UUID database epoch; each never-deleted row has strictly increasing signed positive revision, checked before overflow. Missing slot has revision zero, epoch+scope-bound token, no row; no tombstone resurrection. An externally deleted and recreated database gets a distinct epoch, so old observations cannot authorize writes. Manual database replacement/restoration while handles are open or arbitrary filesystem tampering is outside this local CAS contract.

SQL uses Android framework SQLite, no third-party dependency. Worker thread only. One exclusive transaction reads/initializes epoch and exact canonical row, compares exact observation, inserts only on confirmed absence or updates one existing row with the exact revision predicate, validates readback inside transaction, sets success and returns receipt only after `endTransaction()` and close return. A known stale comparison returns null after clean transaction; exceptions including lock/corruption/write/ack uncertainty are not retries and are not "missing". Controller already fences and reads actual committed observation again. Explicit FULL synchronous requested on open and checked on pinned transaction together with safe disk journal mode; unsupported platform default/configuration fails closed. Non-destructive corruption handler throws, unknown database version/unversioned nonempty schema or any other noncanonical version-one inventory (including constraints, triggers, views, and indexes) or malformed/oversized record never silently replaces. No clear/create-new overwrite or deletion of old routes. Exact Android behavior is unproved until instrumented.

## Test contract before consumer adoption

The ordinary Linux CI compiles the pure Java codec and schema guard, exercises the protected host against the actual JNI engine, and feeds actual Python host SQLite inventory to the same pure Java schema guard. That does not exercise the Android framework transaction or error handler.

- Pure fixture: canonical input-only bytes for both family/bands, quoted UInt64 max, 4096 tuples without claiming replay legality; malformed/extra/duplicate/wrong family/recipe/noncanonical numeric and out-of-bound input. Actual existing host/JNI route replay still required for real accepted records.
- Framework API26 Java 8 compile against actual Android SDK, then instrumented device/emulator: two independent store instances and independent DB connections both observe missing and race different valid initial candidate: one commit, other definite conflict (or exception on lock, then authoritative reopen). Repeat two writers on same existing revision; assert no silent overwrite. Actual process termination after commit before ack must reopen and see authoritative record; no blind retry. Simulate lost acknowledgement via outer Store wrapper throwing after actual SQLite commit, and assert the existing controller fences/reopens without playing unconfirmed candidate.
- Undo to the exact old bytes (ABA), stale prior revision and old restart ticket must fail; same owner/slot/occurrence but other family, other owner/slot/occurrence, fresh database epoch must not accept old token. Explicit recipe, payload, key and revision corruption/unknown schema/oversized row: throw, bytes untouched, no automatic deletion; include Android error-handler behavior, failed/reopened transactions, configured FULL + journal check and cold/warm DB open (timings not asserted without measurement).
- Before integrating either game, snapshot existing legacy numeric/tactical/spatial/graph files byte-for-byte and all unrelated product slots; verify after dedicated play and process relaunch. Actual scoped store exercised through ordinary visible controls, cancellation, accepted restart/undo, app relaunch on both games. No purchase/reward/ranking/sync changes. APK/device parity separately.

Reference: [SQLiteDatabase](https://developer.android.com/reference/android/database/sqlite/SQLiteDatabase), [AtomicFile](https://developer.android.com/reference/android/util/AtomicFile), [SharedPreferences](https://developer.android.com/reference/android/content/SharedPreferences). Existing AtomicFile stores intentionally only guarantee a process lock; do not repurpose those files or SharedPreferences for new cross-connection CAS.

## Framework-open safety and instrumentable proof

The dedicated database uses SQLite's default BINARY collation for fixed ASCII
scope keys. Open with `NO_LOCALIZED_COLLATORS` (Android API 1) consistently:
Android's connection initialization otherwise may create/delete/insert
`android_metadata` and reindex before this adapter checks schema. An unexpected
metadata trigger could change another scope before rejection. This flag skips
that framework locale initialization; the existing optional canonical metadata
table is still recognized but never rewritten by this adapter. See
[Android SQLiteDatabase flags](https://developer.android.com/reference/android/database/sqlite/SQLiteDatabase#NO_LOCALIZED_COLLATORS)
and [AOSP SQLiteConnection locale initialization](https://android.googlesource.com/platform/frameworks/base/%2B/c00df6d/core/java/android/database/sqlite/SQLiteConnection.java).
SQLite itself may still perform normal recovery/journaling; this is not a claim
that every file header byte remains unchanged during an open.

The existing Android ABI job invokes `tools/android-framework-proof.sh` with its
installed SDK and JDK 17. The script verifies the SDK platform API identity,
prints the jar hash, compiles the actual store and Android instrumentation
witness using Java 8, and explicitly reports missing API26 versus available API35.
It downloads nothing and does not build, sign, install or run an APK.

`DedicatedSqliteInstrumentedWitness` is a real framework instrumentation entry
point, **not executed by the compile job**. A future independently approved
neutral disposable target package `com.mohanpednekar.puzzlemechanics.proof`
must bundle the exact neutral JNI/Swift libraries and register the witness with
`android:targetPackage` equal to that exact target. It rejects a product target
and writes only a fresh UUID subdirectory in the target's private no-backup
directory. Use a neutral test-only manifest and isolated device/emulator.
No product manifest, store pin, signing or packaging is changed here.

The witness uses actual engine-accepted histories for both families/bands,
then two independent store instances racing actual SQLite create and update,
exact winner readback, ABA and scope/epoch rejection. It also injects a lost
ACK only after an actual SQLite commit and verifies fresh engine replay. Its
hostile schema fixture creates a canonical old locale table with deliberately
different locale then adds DELETE/INSERT triggers targeting other records.
Read and CAS must fail closed before the triggers can run; direct SQLite
readback verifies metadata, revision and bytes remain unchanged.
Run on API26 and a current Android version before consumer admission. Separate
process-kill/relaunch before ACK and independent-process racing remain pending;
this witness proves neither until actually instrumented, and it is not a
product visible-control test.
