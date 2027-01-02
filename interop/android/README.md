# Shared Android picture-jigsaw adapter

Neutral, product-independent Java and native Android `Canvas` presentation
adapter over the existing `pictureJigsaw` wire v1 transport
(`PuzzleMechanicsNative.handlePictureJigsawV1`) and the shared drawing
projection introduced in PR #57 (`PictureJigsawPresentation`).

Both Android apps can reuse the exact same adapter by injecting their own imagery
(`JigsawImageProvider`), localized strings and accessible descriptions
(`JigsawLabels`), visual tokens (`JigsawStyle`), isolated durable storage
handler (`PersistenceHandler`), and explicit restart confirmation dialog
(`RestartConfirmationHandler`). No product names, artwork, catalog enablement,
or puzzle-generation/cut/legality logic live here.

## Layout

- `core/com/mohanpednekar/puzzlemechanics/jigsaw/` — pure Java 8 classes with
  no Android SDK or third-party dependencies:
  - `JigsawTransport` — lazy wrapper around `PuzzleMechanicsNative.handlePictureJigsawV1`.
  - `JigsawJson` — bounded, strict UTF-8 JSON parser and encoder (rejects
    duplicate keys, invalid UTF-8, floats, exponents, leading zeros, `-0`,
    integer overflow, trailing tokens, and excessive nesting/size).
  - `PictureJigsawIdentity` — canonical UInt64 decimal seed strings (never
    signed `long` or floating-point).
  - `PictureJigsawPlacement`, `PictureJigsawSelection`, `PictureJigsawScene`,
    `PictureJigsawWireResult` — immutable mirrors of the wire v1 contract.
  - `PictureJigsawClient` — bounded request/response encoder and decoder for
    `capabilities`, `generate`, `open`, `presentation`, `place`, `undo`, and
    `restart`.
  - `JigsawViewportMath` — uniform board/tray scaling, 3×3
    `android.graphics.Matrix` composition (`bitmap -> picture -> sourceToScene -> viewport`),
    and row-major board hit-testing.
  - `JigsawLabels` — injectable labels and accessible edge descriptions.
  - `PictureJigsawController` — serialized worker/delivery transactions; each
    intent uses the previous committed state. Accepted durable candidates are
    committed only after the consumer callback succeeds; ephemeral selection
    never alters accepted placements. Pending identity replacement fences old
    input. Confirmation tickets bind exact identity, history and attachment.
  - `JigsawVirtualFocus` — pure focus/hover bookkeeping used by the native
    virtual-cell provider.
- `android/com/mohanpednekar/puzzlemechanics/jigsaw/android/` — framework-only
  Android `View` / `Canvas` classes (`minSdk = 26`, no AndroidX dependency):
  - `JigsawImageProvider`, `JigsawStyle` — injected imagery and neutral style tokens.
  - `JigsawBoardView` — uniform-scale board renderer using exact engine
    `clipOutline` and `sourceToScene`, tap/D-pad/drag-and-drop placement, and
    virtual `AccessibilityNodeProvider` cell nodes with real focus/clear,
    touch exploration hover, visible clipped bounds and scene invalidation.
  - `JigsawPieceView` — tray tile renderer fitting `drawing.bounds` uniformly so
    protruding tabs remain visible, with TalkBack edge descriptions.
  - `PictureJigsawView` — composite view pairing board, live status region,
    Rotate/Undo/Restart controls (≥ 48dp touch targets), and scrollable tray.
- `test/com/mohanpednekar/puzzlemechanics/jigsaw/PictureJigsawAdapterTest.java`
  — standalone host JVM tests using a synthetic wire-contract transport double
  and independent controlled worker/delivery queues.
- `test/.../PictureJigsawNativeWitness.java` — live JVM/JNI/Swift wire test,
  including actual omitted nil optionals, all rotations, accepted placement
  and replay/undo/restart on both real puzzle levels.

## Verification commands

```sh
# 1. Host Java 8 compile (core + JNI declaration + tests) and run host tests
mkdir -p /tmp/jigsaw-host
javac --release 8 -Xlint:all,-options -Werror -d /tmp/jigsaw-host \
  interop/jni/java/com/mohanpednekar/puzzlemechanics/PuzzleMechanicsNative.java \
  $(find interop/android/core interop/android/test -name '*.java')
java -cp /tmp/jigsaw-host \
  com.mohanpednekar.puzzlemechanics.jigsaw.PictureJigsawAdapterTest

# 2. Android framework compile check against API 35 android.jar
mkdir -p /tmp/jigsaw-android
javac --release 8 -Xlint:all,-options -Werror \
  -cp "$ANDROID_HOME/platforms/android-35/android.jar:/tmp/jigsaw-host" \
  -d /tmp/jigsaw-android \
  $(find interop/android/android -name '*.java')
```

## Host native witness (Linux)

With an existing trusted Swift toolchain and JDK headers, build the unmodified
neutral C product and JNI bridge; this does not require Android, a Mac, or a
provider account. Example:

```sh
swift build --product PuzzleMechanicsC
mkdir -p /tmp/jigsaw-jni
cc -shared -fPIC -Wall -Wextra -Werror \
  -I"$JAVA_HOME/include" -I"$JAVA_HOME/include/linux" \
  interop/jni/puzzle_mechanics_jni.c -L"$PWD/.build/debug" -lPuzzleMechanicsC \
  -Wl,-rpath,"$PWD/.build/debug" -o /tmp/jigsaw-jni/libpuzzle_mechanics_jni.so
java -cp /tmp/jigsaw-host -Djava.library.path=/tmp/jigsaw-jni \
  com.mohanpednekar.puzzlemechanics.jigsaw.PictureJigsawNativeWitness
```

For a JDK runtime image containing the compiler module but not `javac` or
`ct.sym`, the same source/target-8 warning-clean check is available via
`java -m jdk.compiler/com.sun.tools.javac.Main -source 8 -target 8 -Xlint:all,-options -Werror ...`;
unlike `--release 8`, it does not independently prove the Java 8 standard-library
API surface.

## Consumer transaction and attachment contract

Provide the persistence handler before generating or mutating progress. It must
atomically commit the exact accepted input-only candidate synchronously, or
throw without changing the durable record. The controller processes the next
intent only after that delivery transaction finishes, and never exposes a
candidate as accepted if persistence failed. Opening existing history does not
write it again. Reassigning/detaching the listener invalidates any old pending
candidate before it commits; the attached view also fences every queued
callback by its exact controller and attachment, including persistence. A new
controller without a scene clears old controls and drawing. A stale
confirmation or cancelled ticket cannot restart a different identity or
accepted history.

Standalone board/piece views must use the same fresh local drag-context token
per render; a composite view does this automatically. Old or external text
drags cannot place pieces in a newly rendered board.

## Boundaries and current limitations

- Does not modify `Package.swift`, any Swift/SwiftUI source, CI workflows, or
  product catalogs.
- `PictureJigsawAdapterTest` exercises synthetic protocol and controlled queue
  cases. `PictureJigsawNativeWitness` separately proves the actual existing
  JVM/JNI/Swift host transport; it does not replace an Android device proof.
- Android framework compilation proves API compatibility against `android.jar`
  only; it is **not** emulator, physical device, rendering screenshot, or
  TalkBack verification.
- Consumer apps remain responsible for bundling the native libraries, isolated
  atomic persistence, explicit restart confirmation UI, licensed imagery, and
  localized strings.
