#!/usr/bin/env bash
set -euo pipefail
# Each matrix job owns exactly one suite. A first attempt that fails without
# any failed Dart scenario (Gradle build, last scenario never started, hang) is
# retried once, and the suite is reported as flaky (tool/e2e/retry.py).
target=${E2E_TARGET:?E2E_TARGET must select one suite}
case "$target" in
  patrol_test/*_test.dart)
    [[ "$target" != *..* && -f "$target" ]] || exit 2 ;;
  *) echo 'Invalid Patrol target' >&2; exit 2 ;;
esac
# The V1 suites need no account; those of accounts/ (outside V1) read the
# private file written by tool/e2e/prepare.py.
config=patrol_test/e2e.env.json
[[ "$target" != patrol_test/accounts/* ]] || config=.env.json
logs=${RUNNER_TEMP:-/tmp}
retry_note="$logs/e2e-retry.txt"
rm -f "$retry_note"

# Includes compilation and instrumented execution; each Dart scenario has 3 min.
# Kill a stuck child after a grace period so the runner cannot hang indefinitely.
attempt() {
  local status=0
  timeout --kill-after=30s 22m patrol test --target "$target" --dart-define-from-file="$config" \
    2>&1 | tee "$logs/patrol-attempt-$1.log" || status=${PIPESTATUS[0]}
  return "$status"
}

# A scenario whose instrumentation process crashes leaves no stack in the
# JUnit nor in the per-test logcat: keep the device log and the details file
# the test orchestrator writes on the device (text only, scrubbed by
# collect_reports.py).
keep_device_logs() {
  mkdir -p "$1"
  adb logcat -d -t 20000 > "$1/logcat-device.txt" 2>/dev/null || true
  adb pull /sdcard/Android/media/androidx.test.orchestrator "$1/orchestrator" > /dev/null 2>&1 || true
}

status=0
attempt 1 || status=$?
[ "$status" -ne 0 ] || exit 0
keep_device_logs build/e2e-device/attempt-1
if ! why=$(python3 tool/e2e/retry.py "$logs/patrol-attempt-1.log" "$status"); then
  exit "$status"
fi
echo "::warning title=E2E retried::$target: $why; second and last attempt."
# The second attempt's device logs start empty: the first one's are kept.
adb logcat -c > /dev/null 2>&1 || true
adb shell rm -rf /sdcard/Android/media/androidx.test.orchestrator > /dev/null 2>&1 || true
# Keep the first attempt's reports apart: only the second one is the result.
mkdir -p build/e2e-first-attempt
for folder in build/app/reports/androidTests build/app/outputs/androidTest-results; do
  if [ -d "$folder" ]; then
    mkdir -p "build/e2e-first-attempt/$(dirname "$folder")"
    mv "$folder" "build/e2e-first-attempt/$folder"
  fi
done
printf '%s\n' "$why" > "$retry_note"
status=0
attempt 2 || status=$?
[ "$status" -eq 0 ] || keep_device_logs build/e2e-device/attempt-2
exit "$status"
