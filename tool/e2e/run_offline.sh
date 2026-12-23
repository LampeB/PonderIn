#!/usr/bin/env bash
# Offline Device E2E (patrol_test/offline/): no account, no secret. Run by
# .github/workflows/e2e-offline.yml on a started emulator; needs patrol_cli.
#
# `patrol test` cannot restart the phone between two tests, and reinstalling
# the app would arm its reminders again (MY_PACKAGE_REPLACED). So the app is
# built and installed before a group of tests, then each test is started by name
# in its own process, as the Android Test Orchestrator does.
set -euo pipefail

app=com.lampeb.ponderin.debug
targets=(patrol_test/offline/*_test.dart)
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
started=$(grep -o "^ *run_test [a-z_]* '[^']*'" "$0" | sort -u | wc -l)
if [ "$written" != "$started" ]; then
  echo "$written tests in patrol_test/offline/, $started started by $0." >&2
  exit 2
fi

# An app as just installed, with what the learner allows in the system settings,
# on a phone that the test before it may have left locked, ringing, with no
# network, with its notifications open, or with the lock screen that the
# emulator starts without.
fresh_app() {
  adb shell cmd connectivity airplane-mode disable || true
  adb emu gsm cancel 5550100 || true # refused when there is no call
  adb shell input keyevent KEYCODE_WAKEUP &&
    adb shell cmd statusbar collapse &&
    adb shell wm dismiss-keyguard &&
    adb shell locksettings set-disabled true &&
    adb shell pm clear "$app" &&
    adb shell pm grant "$app" android.permission.POST_NOTIFICATIONS &&
    adb shell appops set "$app" SCHEDULE_EXACT_ALARM allow
}

# What a test cannot do from inside the phone: it prints `E2E_PHONE <order>`,
# read here in the log of the device. `< /dev/null`: adb would eat the orders.
obey_orders() {
  local line
  while read -r line; do
    case "$line" in
      'E2E_PHONE lock') adb shell input keyevent KEYCODE_SLEEP ;;
      'E2E_PHONE wake') adb shell input keyevent KEYCODE_WAKEUP ;;
      'E2E_PHONE unlock') adb shell wm dismiss-keyguard ;;
      'E2E_PHONE call') adb emu gsm call 5550100 ;;
      'E2E_PHONE answer') adb shell input keyevent KEYCODE_CALL ;;
      'E2E_PHONE hang up') adb emu gsm cancel 5550100 ;;
    esac < /dev/null || true
  done
}

# run_test <file> <title>: true only when exactly this test ran and passed.
# `am instrument` always exits 0: its output is the result.
run_test() {
  local file=$1 title=$2 start=$SECONDS orders
  local log="$logs/$attempt-${title// /-}.log"
  adb logcat -c || true
  adb logcat -v raw -s flutter:I > >(obey_orders) &
  orders=$!
  timeout --kill-after=10s 11m adb shell "am instrument -w \
    -e class 'com.lampeb.ponderin.MainActivityTest#runDartTest[offline.$file $title]' \
    $app.test/pl.leancode.patrol.PatrolJUnitRunner" 2>&1 | tee "$log" || true
  kill "$orders" || true
  if grep -q '^OK (1 test)' "$log"; then
    echo "- ✅ $title" >> "$summary"
    junit "$file" "$title" $((SECONDS - start)) ''
    return 0
  fi
  if grep -q 'Dart test failed' "$log"; then dart_failed=true; fi
  adb logcat -d -t 20000 > "${log%.log}-logcat.txt" || true
  adb shell dumpsys alarm > "${log%.log}-alarms.txt" || true
  adb shell dumpsys notification > "${log%.log}-notifications.txt" || true
  adb exec-out screencap -p > "${log%.log}.png" || true
  echo "- ❌ $title" >> "$summary"
  junit "$file" "$title" $((SECONDS - start)) '<failure message="See the logs of the run."/>'
  return 1
}

# junit <file> <title> <seconds> <failure or nothing>: one JUnit file per test, for
# tool/test_report.py; a second attempt replaces the first.
junit() {
  printf '<testsuite><testcase classname="%s.dart" name="runDartTest[offline.%s %s]" time="%s">%s</testcase></testsuite>\n' \
    "$1" "$1" "$2" "$3" "$4" > "$logs/junit/TEST-${2// /-}.xml"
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
      if [[ $(adb shell dumpsys package "$app") != *'POST_NOTIFICATIONS: granted=true'* ]]; then
        echo '- ❌ the phone forgot the notification permission' | tee -a "$summary"
        return 1
      fi
      adb shell svc power stayon true && adb shell wm dismiss-keyguard
      return
    fi
  done
  echo '- ❌ the phone did not restart' | tee -a "$summary"
  return 1
}

shown_and_opens() {
  fresh_app &&
    run_test reminders_test 'the daily reminder is shown at its time and a tap on it opens the app'
}

# Android saves a permission on disk only some seconds after it is granted: a
# restart that comes too soon loses it, and the reminder is then blocked.
survives_restart() {
  fresh_app &&
    sleep 20 &&
    run_test reminders_test 'before a phone restart the daily reminder is armed' &&
    restart_phone &&
    run_test reminders_test 'after a phone restart the daily reminder is still shown at its time'
}

locks() {
  fresh_app &&
    adb shell locksettings set-disabled false &&
    run_test hands_free_test 'a locked screen pauses the hands-free session until it is unlocked'
}

is_called() {
  fresh_app &&
    run_test hands_free_test 'a call pauses the hands-free session until it ends'
}

# network <on|off>: waits until the phone reaches the machine that runs it, or
# no longer does.
network() {
  local state
  for _ in {1..30}; do
    state=off
    if adb shell ping -c 1 -W 2 10.0.2.2 > /dev/null 2>&1; then state=on; fi
    if [ "$state" = "$1" ]; then return 0; fi
    sleep 2
  done
  echo "- ❌ the network of the phone did not turn $1" | tee -a "$summary"
  return 1
}

file_to_import() {
  adb push patrol_test/offline/imported_list.json /sdcard/Download/
}

works_offline() {
  fresh_app &&
    file_to_import &&
    adb shell cmd connectivity airplane-mode enable &&
    network off &&
    run_test no_network_test 'a first launch and a whole journey work with no network' &&
    adb shell am force-stop "$app" && # what it kept in memory is gone
    run_test no_network_test 'what was made with no network is there when the app opens again' &&
    network off
}

# Counts what the app sends outside the phone, from Dart or native code. The
# kernel hands all of it to e2e0, an interface that leads nowhere and counts:
# connections by their owner, and the name lookups that Android sends for the
# app, which it marks as the app's. No other app is concerned. The interface has
# no address of its own (they are on lo): Android would announce itself on it.
# The phone's own list of names lacks the IPv6 localhost of the test tool, which
# would otherwise be looked up on the network.
watch_app() {
  uid=$(adb shell cmd package list packages -U | tr -d '\r' | sed -n "s/^package:$app uid://p")
  [[ $uid =~ ^[0-9]+$ ]] || return 1
  adb shell "
    ip link del e2e0 2> /dev/null
    ip link add e2e0 type dummy &&
      echo 0 > /proc/sys/net/ipv6/conf/e2e0/router_solicitations &&
      ip link set e2e0 addrgenmode none && ip link set e2e0 up &&
      ip addr replace 192.0.2.1/32 dev lo && ip addr replace 2001:db8::1/128 dev lo nodad || exit 1
    for address in 192.0.2.1 2001:db8::1; do
      case \$address in *:*) family=-6 ;; *) family=-4 ;; esac
      ip \$family rule del pref 100 2> /dev/null
      ip \$family route add default dev e2e0 src \$address table 7777 &&
        ip \$family rule add pref 100 uidrange $uid-$uid lookup 7777 || exit 1
    done
    hosts=/data/local/tmp/hosts
    printf '127.0.0.1 localhost\n::1 localhost ip6-localhost\n' > \$hosts &&
      chmod 644 \$hosts && chcon u:object_r:system_file:s0 \$hosts &&
      mount -o bind \$hosts /system/etc/hosts" || return 1
  sleep 20 # what the kernel itself sends on a new interface is over
}

# Packets sent so far; nothing at all when the counter cannot be read.
sent() { adb shell cat /sys/class/net/e2e0/statistics/tx_packets | tr -cd '0-9'; }

# The counter works: what is sent under the app's number is seen, whether by
# IPv4, by IPv6 or to look up a name.
counter_works() {
  local before after order
  for order in 'ping -c 1 -W 2 10.0.2.2' 'ping6 -c 1 -W 2 2001:db8::2' \
    "ping -c 1 -W 2 ponderin-$SECONDS.invalid"; do
    before=$(sent)
    adb shell su "$uid" "$order" > /dev/null 2>&1 || true
    after=$(sent)
    [[ -n "$before" && -n "$after" ]] && [ "$after" -gt "$before" ] && continue
    echo "- ❌ what the app sends is not counted ($order)" | tee -a "$summary"
    return 1
  done
}

# Needs root, which the emulator gives: the last scenario, so that the others
# run on a phone as it is sold.
sends_nothing() {
  local before after problem passed=true title='a whole journey with the network on asks nothing of it'
  adb root && adb wait-for-device &&
    fresh_app &&
    file_to_import &&
    network on &&
    watch_app &&
    counter_works || return 1
  before=$(sent)
  run_test no_network_test 'a whole journey with the network on asks nothing of it' || passed=false
  sleep 10 # the lookups that Android still repeats for it are counted too
  after=$(sent)
  echo "- packets sent by the app: $before before the journey, $after after it" | tee -a "$summary"
  if [[ -z "$before" || -z "$after" ]]; then
    problem='the packets of the app could not be read'
  elif [ "$after" != "$before" ]; then
    problem='the app used the network'
    dart_failed=true # what the app does, not a trouble of the runner: no retry
  elif ! counter_works; then
    problem='the counter stopped during the journey'
  else
    "$passed"
    return
  fi
  echo "- ❌ $title: $problem" | tee -a "$summary"
  junit no_network_test "$title" 0 "<failure message=\"$problem\"/>"
  return 1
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
  patrol build android "${targets[@]/#/--target=}" --dart-define TEST_LOCALE=fr "$@"
}

# install_app [option of the build]...
install_app() {
  local apks=build/app/outputs/apk
  rm -rf "$apks" # a build that fails leaves no other app in its place
  # Maven Central sometimes refuses a download (429): one retry, as in run.sh.
  if ! build "$@"; then
    retried 'The app build failed'
    sleep 60
    build "$@"
  fi
  adb install -r "$apks/debug/app-debug.apk"
  adb install -r "$apks/androidTest/debug/app-debug-androidTest.apk"
}

status=0
install_app --dart-define TEST_MODE=true
scenario locks || status=1
scenario is_called || status=1
scenario shown_and_opens || status=1
scenario survives_restart || status=1
# TEST_MODE skips the starter lists, the voice and more: the proof with no
# network runs on the app as learners have it.
install_app
scenario works_offline || status=1
scenario sends_nothing || status=1
exit "$status"
