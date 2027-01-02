#!/usr/bin/env bash
# Cross-link proof only. Requires a pre-provisioned Android NDK r30 and exact
# open-source Swift 6.4.4 host + verified Android SDK bundle. No emulation,
# Android packaging, publishing, credentials, or download/license acceptance.
set -euo pipefail
trap 'echo "Android probe failed at line $LINENO" >&2' ERR

src="$(realpath "${1:?repository path required}")"
out="$(realpath "${2:?scratch output path required}")"
: "${ANDROID_NDK_HOME:?preinstalled Android NDK required}"
ndk="$(realpath "$ANDROID_NDK_HOME")"
sdk_id=swift-6.4.4-RELEASE_android
sdks="$out/swift-sdks"

echo "Verify compiler and persisted SDK directory"
swift --version | grep -F 'Swift version 6.4.4'
test -d "$sdks"
swift sdk list --swift-sdks-path "$sdks" | grep -Fx "$sdk_id"
echo "Verify mounted NDK revision"
grep -Eq '^Pkg.Revision[[:space:]]*=[[:space:]]*30\.0\.16248370[[:space:]]*$' "$ndk/source.properties"
tools="$ndk/toolchains/llvm/prebuilt/linux-x86_64/bin"
readelf="$tools/llvm-readelf"
nm="$tools/llvm-nm"
test -x "$readelf"
test -x "$nm"
echo "NDK compiler and ELF tools present"
test -f "$src/Package.swift" && test -f "$src/interop/jni/puzzle_mechanics_jni.c"
mkdir -p "$out"

probe() {
  local abi="$1" swift_triple="$2" clang_triple="$3" machine="$4"
  local scratch="$out/build/$abi" destination="$out/probe/$abi" bin lib jni header dynamic
  mkdir -p "$scratch" "$destination"
  echo "Cross-compiling $abi (API 26: current PanchaTarka Android minimum)"
  swift build --package-path "$src" --scratch-path "$scratch" \
    --swift-sdks-path "$sdks" --swift-sdk "$sdk_id" --triple "$swift_triple" --product PuzzleMechanicsC -c release
  bin="$(swift build --package-path "$src" --scratch-path "$scratch" \
    --swift-sdks-path "$sdks" --swift-sdk "$sdk_id" --triple "$swift_triple" --show-bin-path -c release)"
  lib="$bin/libPuzzleMechanicsC.so"
  test -s "$lib"
  "$tools/$clang_triple-clang" -std=c11 -Wall -Wextra -Werror \
    -shared -fPIC "$src/interop/jni/puzzle_mechanics_jni.c" \
    -L"$bin" -lPuzzleMechanicsC -Wl,-z,defs -Wl,-soname,libpuzzle_mechanics_jni.so \
    -o "$destination/libpuzzle_mechanics_jni.so"
  jni="$destination/libpuzzle_mechanics_jni.so"
  test -s "$jni"

  # Confirm these are the correct target shared objects and the bridge uses
  # the local ABI, not a host-JVM library or an accidental executable.
  for artifact in "$lib" "$jni"; do
    header="$("$readelf" -h "$artifact")"
    dynamic="$("$readelf" -d "$artifact")"
    grep -E 'Type:.*DYN|Machine:' <<< "$header"
    grep -Eq "Machine:.*($machine)" <<< "$header"
    grep -Eq 'Type:.*DYN' <<< "$header"
    if grep -Eq '(RUNPATH|RPATH).*(\[|:)/' <<< "$dynamic"; then
      echo "Unexpected absolute runtime path in $artifact" >&2
      return 1
    fi
    grep -E 'NEEDED|SONAME' <<< "$dynamic" || true
    stat -c '%n: %s bytes (unpackaged)' "$artifact"
  done
  "$nm" -D --defined-only "$lib" > "$destination/swift-symbols.txt"
  "$nm" -D --defined-only "$jni" > "$destination/jni-symbols.txt"
  grep -Eq '[[:space:]]puzzle_wire_v1_handle$' "$destination/swift-symbols.txt"
  grep -Eq '[[:space:]]practice_wire_v1_handle$' "$destination/swift-symbols.txt"
  grep -Eq '[[:space:]]practice_wire_v2_handle$' "$destination/swift-symbols.txt"
  grep -Eq '[[:space:]]practice_check_v1_handle$' "$destination/swift-symbols.txt"
  grep -Eq '[[:space:]]picture_jigsaw_wire_v1_handle$' "$destination/swift-symbols.txt"
  grep -Eq '[[:space:]]clue_loop_fence_wire_v1_handle$' "$destination/swift-symbols.txt"
  grep -Eq '[[:space:]]bridge_network_wire_v1_handle$' "$destination/swift-symbols.txt"
  grep -Eq '[[:space:]]practice_capabilities_v1_read$' "$destination/swift-symbols.txt"
  grep -Eq '[[:space:]]Java_com_mohanpednekar_puzzlemechanics_PuzzleMechanicsNative_handle$' "$destination/jni-symbols.txt"
  grep -Eq '[[:space:]]Java_com_mohanpednekar_puzzlemechanics_PuzzleMechanicsNative_handlePractice$' "$destination/jni-symbols.txt"
  grep -Eq '[[:space:]]Java_com_mohanpednekar_puzzlemechanics_PuzzleMechanicsNative_handlePracticeV2$' "$destination/jni-symbols.txt"
  grep -Eq '[[:space:]]Java_com_mohanpednekar_puzzlemechanics_PuzzleMechanicsNative_handlePracticeCheckV1$' "$destination/jni-symbols.txt"
  grep -Eq '[[:space:]]Java_com_mohanpednekar_puzzlemechanics_PuzzleMechanicsNative_handlePictureJigsawV1$' "$destination/jni-symbols.txt"
  grep -Eq '[[:space:]]Java_com_mohanpednekar_puzzlemechanics_PuzzleMechanicsNative_handleClueLoopFenceV1$' "$destination/jni-symbols.txt"
  grep -Eq '[[:space:]]Java_com_mohanpednekar_puzzlemechanics_PuzzleMechanicsNative_handleBridgeNetworkV1$' "$destination/jni-symbols.txt"
  grep -Eq '[[:space:]]Java_com_mohanpednekar_puzzlemechanics_PuzzleMechanicsNative_readPracticeCapabilitiesV1$' "$destination/jni-symbols.txt"
  grep -F '(NEEDED)' <<< "$dynamic" | grep -F '[libPuzzleMechanicsC.so]'
  echo "Android $abi: linked neutral Swift C ABI and JNI exported symbols verified (not executed)"
}

probe arm64-v8a aarch64-unknown-linux-android26 aarch64-linux-android26 'AArch64'
probe x86_64 x86_64-unknown-linux-android26 x86_64-linux-android26 'X86-64|x86-64'
echo 'Both Android ELF/JNI cross-link probes passed; no emulator/device or APK/AAR proof.'
