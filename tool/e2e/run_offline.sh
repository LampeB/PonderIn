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
rm -rf "$logs"
mkdir -p "$logs/junit"
summary=${GITHUB_STEP_SUMMARY:-/dev/null}

# This script erases the app's data and restarts the device: never a phone.
if [[ "$(adb get-serialno)" != emulator-* ]]; then
  echo 'Not an emulator: nothing was run.' >&2
  exit 2
fi

# A test that no line below starts would never run: as many tests in the
# folder as titles in the `run_test` lines here (each run checks its title).
written=$(grep -rhoi --include='*.dart' 'patrolTest(' patrol_test/offline | wc -l)
started=$(grep -o "^ *run_test '[^']*'" "$0" | sort -u | wc -l)
if [ "$written" != "$started" ]; then
  echo "$written tests in patrol_test/offline/, $started started by $0." >&2
  exit 2
fi

# An app as just installed, with what the learner allows in the system settings.
fresh_app() {
  adb shell pm clear "$app" &&
    adb shell pm grant "$app" android.permission.POST_NOTIFICATIONS &&
    adb shell appops set "$app" SCHEDULE_EXACT_ALARM allow
}

# run_test <title>: true only when exactly this test ran and passed.
# `am instrument` always exits 0: its output is the result.
run_test() {
  local log="$logs/$attempt-${1// /-}.log" start=$SECONDS
  adb logcat -c || true
  timeout --kill-after=10s 11m adb shell "am instrument -w \
    -e class 'com.lampeb.ponderin.MainActivityTest#runDartTest[$suite $1]' \
    $app.test/pl.leancode.patrol.PatrolJUnitRunner" 2>&1 | tee "$log" || true
  if grep -q '^OK (1 test)' "$log"; then
    echo "- ✅ $1" >> "$summary"
    junit "$1" $((SECONDS - start)) ''
    return 0
  fi
  if grep -q 'Dart test failed' "$log"; then dart_failed=true; fi
  adb logcat -d -t 20000 > "${log%.log}-logcat.txt" || true
  adb shell dumpsys alarm > "${log%.log}-alarms.txt" || true
  adb exec-out screencap -p > "${log%.log}.png" || true
  echo "- ❌ $1" >> "$summary"
  junit "$1" $((SECONDS - start)) '<failure message="See the logs of the run."/>'
  return 1
}

# junit <title> <seconds> <failure or nothing>: one JUnit file per test, for
# tool/test_report.py; a second attempt replaces the first.
junit() {
  printf '<testsuite><testcase name="runDartTest[%s %s]" time="%s">%s</testcase></testsuite>\n' \
    "$suite" "$1" "$2" "$3" > "$logs/junit/TEST-${1// /-}.xml"
}

# retried <what>: reports a second attempt in the run, its summary and its report.
retried() {
  echo "::warning title=E2E retried::$1; second and last attempt."
  echo "- ⚠️ $1: second attempt" >> "$summary"
  echo "$1" >> "$logs/retried.txt"
}

# The system is still busy right after it starts, and a test started then may
# not reach the app: wait until its start-up broadcasts are delivered.
settle() { timeout 60s adb shell am wait-for-broadcast-idle > /dev/null || true; }

boot_id() { timeout 10s adb shell cat /proc/sys/kernel/random/boot_id; }

# A clean restart, as from the power menu: `adb reboot` skips Android's own
# shutdown. The screen then stays on, so that the shade can be read. At most
# 3 and a half minutes with settle: the reminder is armed 4 minutes ahead.
restart_phone() {
  local before now deadline
  before=$(boot_id) || return 1
  adb shell svc power reboot || true # the connection drops: any status
  deadline=$((SECONDS + ${E2E_RESTART_LIMIT:-120}))
  while [ "$SECONDS" -lt "$deadline" ]; do
    sleep 4
    now=$(boot_id 2> /dev/null) || continue
    if [ "$now" != "$before" ] && [ "$(timeout 10s adb shell getprop sys.boot_completed)" = 1 ]; then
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
  retried "$1 failed but no Dart test did"
  attempt=2
  "$1"
}

build() {
  patrol build android --target "$target" \
    --dart-define TEST_MODE=true --dart-define TEST_LOCALE=fr
}
# Maven Central sometimes refuses a download (429): one retry, as in run.sh.
if ! build; then
  retried 'The app build failed'
  sleep 60
  build
fi
apks=build/app/outputs/apk
adb install -r "$apks/debug/app-debug.apk"
adb install -r "$apks/androidTest/debug/app-debug-androidTest.apk"

status=0
scenario shown_and_opens || status=1
scenario survives_restart || status=1
exit "$status"
