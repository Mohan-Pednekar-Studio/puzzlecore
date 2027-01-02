#!/usr/bin/env bash
# Compile only against the runner's already-installed Android framework SDK.
set -euo pipefail
root="${1:?source root}"
sdk="${2:?installed Android SDK}"
out="${3:?fresh output directory}"
javac="${JAVA_HOME_17_X64:?installed JDK 17 required}/bin/javac"
test -x "$javac"
test ! -e "$out"
mkdir -p "$out/core"
mapfile -t core < <(find "$root/interop/android/core" -type f -name '*.java' | sort)
test "${#core[@]}" -gt 0
"$javac" --release 8 -Xlint:all -Werror -d "$out/core" \
  "$root/interop/jni/java/com/mohanpednekar/puzzlemechanics/PuzzleMechanicsNative.java" "${core[@]}"
store="$root/interop/android/android/com/mohanpednekar/puzzlemechanics/dedicated/android/DedicatedSqliteStore.java"
witness="$root/interop/android/instrumented/com/mohanpednekar/puzzlemechanics/dedicated/android/DedicatedSqliteInstrumentedWitness.java"
compiled=0
floor=0
for api in 26 35; do
  platform="$sdk/platforms/android-$api"
  jar="$platform/android.jar"
  if [[ ! -s "$jar" ]]; then
    echo "Android API $api SDK not installed; no download and no compile claim for this API."
    continue
  fi
  grep -Eq "^AndroidVersion[.]ApiLevel[[:space:]]*=[[:space:]]*$api[[:space:]]*$" "$platform/source.properties"
  sha256sum "$jar"
  mkdir "$out/api-$api"
  "$javac" --release 8 -Xlint:all -Werror -cp "$jar:$out/core" -d "$out/api-$api" "$store" "$witness"
  test -s "$out/api-$api/com/mohanpednekar/puzzlemechanics/dedicated/android/DedicatedSqliteStore.class"
  test -s "$out/api-$api/com/mohanpednekar/puzzlemechanics/dedicated/android/DedicatedSqliteInstrumentedWitness.class"
  echo "Actual Android SDK API $api framework and instrumentable witness compile succeeded; not executed on Android."
  compiled=1
  if [[ "$api" == 26 ]]; then floor=1; fi
done
test "$compiled" = 1
if [[ "$floor" == 0 ]]; then
  echo "Android minimum API26 framework compile remains unverified."
fi
