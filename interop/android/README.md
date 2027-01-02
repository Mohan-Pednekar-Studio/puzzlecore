# Shared Android picture-jigsaw adapter

Neutral, product-independent Java and native Android `Canvas` presentation
adapter over the existing `pictureJigsaw` wire v1 transport
(`PuzzleMechanicsNative.handlePictureJigsawV1`) and the shared drawing
projection introduced in PR #57 (`PictureJigsawPresentation`).

Both Android apps reuse the exact same adapter by injecting their own imagery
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
  - `PictureJigsawController` — off-UI-thread coordinator with monotonic
    stale-response protection; ephemeral selection/rotation never alters
    accepted durable placements.
- `android/com/mohanpednekar/puzzlemechanics/jigsaw/android/` — framework-only
  Android `View` / `Canvas` classes (`minSdk = 26`, no AndroidX dependency):
  - `JigsawImageProvider`, `JigsawStyle` — injected imagery and neutral style tokens.
  - `JigsawBoardView` — uniform-scale board renderer using exact engine
    `clipOutline` and `sourceToScene`, tap/D-pad/drag-and-drop placement, and
    virtual `AccessibilityNodeProvider` cell nodes.
  - `JigsawPieceView` — tray tile renderer fitting `drawing.bounds` uniformly so
    protruding tabs remain visible, with TalkBack edge descriptions.
  - `PictureJigsawView` — composite view pairing board, live status region,
    Rotate/Undo/Restart controls (≥ 48dp touch targets), and scrollable tray.
- `test/com/mohanpednekar/puzzlemechanics/jigsaw/PictureJigsawAdapterTest.java`
  — standalone host JVM tests using a synthetic wire-contract transport double.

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

## Boundaries and current limitations

- Does not modify `Package.swift`, any Swift/SwiftUI source, CI workflows, or
  product catalogs.
- `PictureJigsawAdapterTest` verifies the adapter against a synthetic
  wire-contract transport double; it is **not** live execution of the Swift
  generator or JNI shared library.
- Android framework compilation proves API compatibility against `android.jar`
  only; it is **not** emulator, physical device, rendering screenshot, or
  TalkBack verification.
- Consumer apps remain responsible for bundling the native libraries, isolated
  atomic persistence, explicit restart confirmation UI, licensed imagery, and
  localized strings.
