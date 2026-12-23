#!/usr/bin/env bash
# Offline Device E2E (patrol_test/offline/): no account, no secret. Run by
# .github/workflows/e2e-offline.yml on a started emulator; needs patrol_cli.
#
# `patrol test` cannot restart the phone between two tests, and reinstalling
# the app would arm its reminders again (MY_PACKAGE_REPLACED). So the app is
# built and installed once, then each test is started by name in its own
# process, as the Android Test Orchestrator does.
set -euo pipefail

app=com.lampeb.ponderin.debug
suite=offline.reminders_test
target=patrol_test/offline/reminders_test.dart
logs=${E2E_LOGS:-build/e2e-offline}
mkdir -p "$logs"
summary=${GITHUB_STEP_SUMMARY:-/dev/null}

# This script erases the app's data and restarts the device: never a phone.
if [[ "$(adb get-serialno)" != emulator-* ]]; then
  echo 'Not an emulator: nothing was run.' >&2
  exit 2
fi

# A test of the file that is not started below would never run.
while read -r title; do
  if ! grep -qF "run_test $title" "$0"; then
    echo "Test not started by $0: $title" >&2
    exit 2
  fi
done < <(grep -A1 'patrolTest($' "$target" | grep -o "'.*'")

patrol build android --target "$target" \
  --dart-define TEST_MODE=true --dart-define TEST_LOCALE=fr
apks=build/app/outputs/apk
adb install -r "$apks/debug/app-debug.apk"
adb install -r "$apks/androidTest/debug/app-debug-androidTest.apk"

# An app as just installed, with what the learner allows in the system settings.
fresh_app() {
  adb shell pm clear "$app" &&
    adb shell pm grant "$app" android.permission.POST_NOTIFICATIONS &&
    adb shell appops set "$app" SCHEDULE_EXACT_ALARM allow
}

# run_test <title>: true only when exactly this test ran and passed.
# `am instrument` always exits 0: its output is the result.
run_test() {
  local log="$logs/$attempt-${1// /-}.log"
  adb logcat -c || true
  timeout --kill-after=10s 11m adb shell "am instrument -w \
    -e class 'com.lampeb.ponderin.MainActivityTest#runDartTest[$suite $1]' \
    $app.test/pl.leancode.patrol.PatrolJUnitRunner" 2>&1 | tee "$log" || true
  if grep -q '^OK (1 test)' "$log"; then
    echo "- ✅ $1" >> "$summary"
    return 0
  fi
  if grep -q 'Dart test failed' "$log"; then dart_failed=true; fi
  adb logcat -d -t 20000 > "${log%.log}-logcat.txt" || true
  adb shell dumpsys alarm > "${log%.log}-alarms.txt" || true
  adb exec-out screencap -p > "${log%.log}.png" || true
  echo "- ❌ $1" >> "$summary"
  return 1
}

# The system is still busy right after it starts, and a test started then may
# not reach the app: wait until its start-up broadcasts are delivered.
settle() { timeout 90s adb shell am wait-for-broadcast-idle > /dev/null || true; }

boot_id() { adb shell cat /proc/sys/kernel/random/boot_id; }

# A clean restart, as from the power menu: `adb reboot` skips Android's own
# shutdown. The screen then stays on, so that the shade can be read.
restart_phone() {
  local before now
  before=$(boot_id) || return 1
  adb shell svc power reboot || true # the connection drops: any status
  for _ in {1..60}; do
    sleep 4
    now=$(boot_id 2> /dev/null) || continue
    if [ "$now" != "$before" ] && [ "$(adb shell getprop sys.boot_completed)" = 1 ]; then
      settle
      adb shell svc power stayon true && adb shell wm dismiss-keyguard
      return
    fi
  done
  echo '- ❌ the phone did not restart' | tee -a "$summary"
  return 1
}

shown_and_opens() {
  fresh_app &&
    run_test 'the daily reminder is shown at its time and a tap on it opens the app'
}

survives_restart() {
  fresh_app &&
    run_test 'before a phone restart the daily reminder is armed' &&
    restart_phone &&
    run_test 'after a phone restart the daily reminder is still shown at its time'
}

# One retry when no Dart test failed (emulator or runner trouble), reported as
# in run.sh. A test that fails on its own check is never retried.
scenario() {
  dart_failed=false
  attempt=1
  "$1" && return 0
  [ "$dart_failed" = false ] || return 1
  echo "::warning title=E2E retried::$1: failed but no Dart test did; second and last attempt."
  echo "- ⚠️ $1: second attempt" >> "$summary"
  attempt=2
  "$1"
}

status=0
scenario shown_and_opens || status=1
scenario survives_restart || status=1
exit "$status"
