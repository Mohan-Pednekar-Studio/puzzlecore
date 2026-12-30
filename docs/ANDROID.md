# Android engine adoption

The preferred feasibility experiment is to compile the same neutral Swift
mechanics sources for Android, rather than maintaining another implementation
of seeded generation, validation and difficulty proof. Keep Android's UI native
(Java/Kotlin), iOS's UI native (SwiftUI), and all game-specific catalogs and
entitlements outside the shared mechanical package.

[Swift 6.3 introduced the official Android SDK](https://www.swift.org/blog/swift-6.3-released/).
The [official Android introduction](https://www.swift.org/documentation/articles/swift-sdk-for-android-getting-started.html)
documents native shared libraries, and [Swift Java's JNI mode](https://docs.swift.org/main/documentation/swiftjavadocumentation/featuresoverview/)
supports Android. Linux compilation on Swift 6.0 remains compatible with the
current package; Android cross-compilation needs a separately pinned supported
Swift SDK, NDK and Java/Gradle toolchain. Follow the matching release's official
[Android build](https://docs.swift.org/main/documentation/swiftandroid/buildingforandroid/)
and [Android test](https://docs.swift.org/latest/documentation/swiftandroid/testing/) guidance.
No Android compilation, bridge, or release is implied by the Linux probe.

## Minimal feasibility milestone

1. Compile the exact reviewed mechanics target into an Android library using
   compatible pinned ARM64 and emulator x86_64 toolchains on Linux.
2. Expose a small versioned JNI interface for generation and deterministic
   validation, using bounded inputs and explicit errors. Keep raw seed bits and
   identifiers stable (unsigned 64-bit seeds must not go through floating point).
   No profile, permission, commerce, service, account, cloud or rank code.
3. Run the same published deterministic fixtures on Linux, iOS and Android for
   V1 and calibrated recipes: complete board identities, givens, solution,
   layout, cage constraints, and evidence. Test malformed boundaries and native
   lifetime handling. No hidden UI interaction or provider state is needed.
4. Embed only a tested AAR/native library in each independent Android app; each
   app pins its engine commit and chooses its own approved families, labels,
   rules copy and resources. Confirm package size, startup, memory, responsive
   offline generation and release-mode shrinker behavior on a real phone.

Use a matching Swift/NDK SDK from official sources; do not add dependencies to
Apple builds or require a Mac runner to validate Android. If native Swift on
Android fails size or reliability constraints, evaluate an existing Android
mechanics implementation against exact deterministic fixtures before choosing
an alternative. Do not silently duplicate the rules or change seeded results.

## Versioned mechanics transport (first source-only slice)

`PuzzleWire` is a native-neutral UTF-8 JSON adapter in the compiled
`PuzzleMechanics` target. Its API is deliberately not JNI yet: a future
Android wrapper will only move bounded byte arrays across the language boundary
and invoke this same adapter. Each call uses a schema version, operation
(generate or exact replay), explicit recipe profile (legacy V1, experimental
calibrated V2, or exclusive Singular V2 replay only), raw puzzle kind and
difficulty, and a **canonical unsigned decimal string** for the seed.
Only supported legacy size overrides are accepted; unknown versions, invalid
seeds, unsupported bands/sizes and bounded calibrated search misses return
machine-readable errors without a puzzle. The generated board includes its
accepted seed and full recipe provenance (both seed fields are decimal strings).
To resume, replay the accepted seed with the same recipe, family, band and
size override. Never silently advance a replay or substitute a band.

A returned board is the engine's existing validated result, including givens,
solution, inequalities, row/column clues, layout and cages. Consumers can
compare equivalent payloads across architectures; they cannot submit an
arbitrary malformed board to the validator through this wire surface. This is
a local, non-authoritative engine interface, not an online scoring endpoint;
do not expose embedded answers as a competitive authority. Invoke the
synchronous engine off the UI thread, limit concurrent generation in the
consumer and leave Android binary distribution disabled until native bridge
lifetime, package-size and real-device parity are actually tested.

The new standalone tests check exact legacy and calibrated round trips,
full unsigned-seed precision, acceptable sizes and malformed/oversized inputs.
No app, player data, provider IDs, signing, network or payment code is changed.


## Native C link probe (source-only, separate product)

`PuzzleMechanicsC` is an optional dynamic SwiftPM product that depends only on
`PuzzleMechanics` (not the consumer resource/policy package). Its C header is
`interop/puzzle_mechanics_wire.h`. It exports one versioned synchronous
function, `puzzle_wire_v1_handle`, using fixed-width lengths and caller-owned,
disjoint buffers. Inputs over 4096 bytes are rejected without reading the
pointer; responses are bounded to 64 KiB. An undersized output remains
untouched and receives only the required count; use the fixed capacity in
a caller to avoid generating twice. The JSON schema/error codes are exactly
those in `PuzzleWire`; the ABI codes describe transport only. The response is
not NUL-terminated, and there is no foreign allocation to release.

The CI probe builds the dynamic product and links an actual C11 executable.
It checks complete byte-for-byte generate/replay equality, full UInt64 seed,
capacity negotiation, no partial/extra output, null arguments and a huge
request length. Existing Swift tests remain the semantic board proof.
The older Swift 6.0 compatibility toolchain uses `@_cdecl`, as documented
in [Swift Android build guidance](https://docs.swift.org/latest/documentation/swiftandroid/buildingforandroid/);
Swift 6.3 adds the supported [`@c` attribute](https://www.swift.org/blog/swift-6.3-released/).
Do not call this an Android library or ship it until the matching Android
SDK builds both ABIs and a thin checked JNI byte-array wrapper is tested on
a real device/emulator. No consumer depends on this product yet.


## JNI host proof (optional consumer bridge)

The thin adapter under `interop/jni` exposes one neutral Java method,
`PuzzleMechanicsNative.handle(byte[])`, over the same C ABI. Java/Kotlin
consumers supply raw UTF-8 request bytes and receive an independent, exact
response byte array. The adapter copies only bounded input, does not pin a Java
array while generation runs, and owns and releases its response buffer in
every path. An oversized input gets the same JSON protocol error without
copying it; null and transport failures raise a Java exception. Protocol errors
are returned normally. No native handles, app IDs, network, provider or save
state are introduced.

CI builds a Linux JNI shared library against the real versioned Swift C ABI,
compiles the Java caller with a host JDK, and runs with `-Xcheck:jni` to exercise
exact byte parity with the direct C consumer, generation/replay, unsigned seed,
malformed request boundaries, independent
response ownership and simultaneous calls. This is **host-JVM evidence only**,
not an Android SDK/NDK build or Android device result. Android packaging, both
ABIs, shrinker, memory, startup and device parity remain explicit adoption
gates. Do not embed this probe or change a consumer's engine revision merely
because the host test passes.

## Android cross-link feasibility probe

A dedicated, path-scoped Linux job uses the official Swift 6.4.4 release
container pinned to the observed registry digest and the exact [checksummed Android SDK](https://www.swift.org/documentation/articles/swift-sdk-for-android-getting-started.html).
It requires the runner's already installed
[NDK r30 (30.0.16248370)](https://developer.android.com/ndk/downloads)
and fails closed if that version is absent. It does not install or accept
new Android SDK licenses. Install the SDK into an explicit persisted scratch directory before mounting source, then
cross-compile without network access using a read-only checkout and NDK.
The ordinary Linux tests remain on their existing compatible toolchain.

`tools/android-abi-probe.sh` builds only the neutral Swift C product and links
the same C JNI adapter for arm64-v8a and x86_64 at API 26 (the current
PanchaTarka Android minimum). It checks shared-object architecture, public
wire/JNI symbols, direct library dependency and unexpected absolute runtime
paths. The job deliberately does not package or upload an AAR/APK, execute a
device/emulator, touch app source, or grant any release authority. Logged
unpackaged library sizes are not installed app sizes. Android runtime
dependency packaging, shrinker, startup/memory checks, emulator and physical
parity still gate consumption even after cross-linking succeeds.

### Runtime closure and 16 KiB ELF readiness (static audit)

The successful cross-link probe prints the Swift and Foundation shared-library
dependencies. Before preparing an Android archive, recursively resolve all
`DT_NEEDED` libraries from the exact SDK and matching NDK runtime directories;
only API 26 NDK stub libraries may be treated as OS-provided. Always bundle
the NDK C++ shared runtime if required. Reject ambiguous/missing dependencies,
wrong architectures, unexpected runtime search paths, and improper SONAMEs. Android API 24+
[supports origin-relative RUNPATH](https://android.googlesource.com/platform/bionic/+/refs/heads/main/android-changes-for-ndk-developers.md);
the audit permits only a single same-directory origin entry, never an
absolute, parent, empty or legacy search path.

The official [Android 16 KiB page-size guide](https://developer.android.com/guide/practices/page-sizes)
also requires compatible native dependency segments. The static closure audit
checks 16 KiB alignment for every non-system shared object and reports its
uncompressed size. The audit is independently exercised against actual Linux
ELF fixtures for correct and broken dependency graphs. Neither host fixtures
nor static Android ELF inspection constitutes emulator/device execution, APK
ZIP alignment, runtime page-size testing or release proof. No archive is
packaged, uploaded or adopted by a consumer.

The optional size experiment uses a matching NDK strip tool on temporary
copies only, checks every dependency and dynamic symbol table before and
after stripping, repeats the closure audit, and computes the independent
deflate payload size. The reported values are estimates, not an APK/AAR,
installed-size, Play Store download-size or device-runtime claim. Files in
the pinned SDK and original build are not modified.
