#!/usr/bin/env bash
# Runs one or more Patrol test targets against an already-booted Android
# emulator.
#
# Invoked as a single line from the `reactivecircus/android-emulator-runner`
# `script` input: that action executes the script line by line, so anything
# relying on multi-line shell (backslash continuations, variables) must live
# in a file like this one.
#
# Usage: run-patrol-emulator.sh <target> [<target> ...]
#        (device id defaults to emulator-5554)
set -euo pipefail

if [[ "$#" -lt 1 ]]; then
  echo "::error::usage: run-patrol-emulator.sh <target> [<target> ...]" >&2
  exit 2
fi

DEVICE="${PATROL_DEVICE:-emulator-5554}"
ADB="${ANDROID_SDK_ROOT:-/usr/local/lib/android/sdk}/platform-tools/adb"
APP_PACKAGE="app.twake.android.chat"

export PATH="$PATH:$HOME/.pub-cache/bin"

if [[ ! -f .env.cicd ]]; then
  echo "::error::.env.cicd is missing (run the fixture provisioning step before this script)"
  exit 1
fi

echo "=== env file diagnostics (keys + value lengths) ==="
while IFS='=' read -r key value; do
  [[ -z "$key" || "$key" == \#* ]] && continue
  printf '%s=%s chars\n' "$key" "${#value}"
done < .env.cicd

target_args=()
for target in "$@"; do
  target_args+=(--target "$target")
done

echo "=== patrol test on $DEVICE ==="
printf '  target: %s\n' "$@"

# A launcher that stops responding at boot leaves a dialog over every test.
"$ADB" -s "$DEVICE" shell settings put global hide_error_dialogs 1 || true
"$ADB" -s "$DEVICE" shell am force-stop com.google.android.apps.nexuslauncher || true

# Capture logcat so a native crash ("Process crashed") can be diagnosed: the
# Gradle output alone does not say why the app process died.
"$ADB" -s "$DEVICE" logcat -c || true
"$ADB" -s "$DEVICE" logcat > logcat.txt 2>&1 &
logcat_pid=$!

set +e
# Bound a hung test (e.g. an external MXID lookup against an isolated Synapse)
# instead of letting the job run until the 90m job timeout. The timeout covers
# the Gradle build too (~15m), so it must stay well above that.
PATROL_WALL_TIMEOUT="${PATROL_WALL_TIMEOUT:-40m}"
timeout --signal=INT --kill-after=2m "$PATROL_WALL_TIMEOUT" \
  patrol test \
    -d "$DEVICE" \
    "${target_args[@]}" \
    --dart-define-from-file .env.cicd \
    -v
status=$?
set -e

if [[ "$status" -eq 124 ]]; then
  echo "::error::patrol test exceeded the $PATROL_WALL_TIMEOUT wall-clock timeout."
fi

kill "$logcat_pid" 2>/dev/null || true
wait "$logcat_pid" 2>/dev/null || true

echo "=== crash signatures from logcat ==="
grep -aE -A30 "FATAL EXCEPTION|Fatal signal|SIGSEGV|SIGABRT|Process crashed|tombstone|Abort message" logcat.txt \
  | tail -n 200 || true

# Collected here: the emulator is killed right after this script.
if [[ "$status" -ne 0 ]]; then
  diagnostics_dir="patrol-diagnostics"
  mkdir -p "$diagnostics_dir"
  cp logcat.txt "$diagnostics_dir/" || true
  "$ADB" -s "$DEVICE" logcat -b crash -d > "$diagnostics_dir/logcat-crash.txt" 2>&1 || true
  "$ADB" -s "$DEVICE" logcat -b events -d > "$diagnostics_dir/logcat-events.txt" 2>&1 || true
  "$ADB" -s "$DEVICE" shell dumpsys activity exit-info "$APP_PACKAGE" \
    > "$diagnostics_dir/exit-info.txt" 2>&1 || true
  cp -R build/app/outputs/androidTest-results "$diagnostics_dir/" 2>/dev/null || true
  # upload-artifact rejects these characters, and file names carry test names.
  find "$diagnostics_dir" -depth -name '*[<>:"|?*]*' | while IFS= read -r path; do
    target="$(dirname "$path")/$(basename "$path" | tr '<>:"|?*' '_')"
    candidate="$target"
    n=1
    while [[ -e "$candidate" ]]; do
      candidate="$target.$n"
      n=$((n + 1))
    done
    mv "$path" "$candidate"
  done
fi

exit "$status"
