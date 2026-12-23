"""run_offline.sh with fake adb and patrol: what is run, retried and reported."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
FOLDER = 'patrol_test/offline'
LOCKED, CALLED = 'a locked screen pauses', 'a call pauses'
SHOWN, BEFORE, AFTER = 'shown at its time and', 'before a phone restart', 'after a phone restart'

# FAKE_FAIL names the test that fails, FAKE_HOW its output; a crash happens once.
# FAKE_ORDER is what the tests print for the script in the log of the phone.
ADB = r'''#!/bin/bash
echo "$*" >> calls
case "$*" in
  get-serialno) echo "${FAKE_SERIAL:-emulator-5554}" ;;
  *"am instrument"*)
    if [ -n "$FAKE_FAIL" ] && [[ "$*" == *"$FAKE_FAIL"* ]]; then
      case "$FAKE_HOW" in
        dart) echo 'java.lang.AssertionError: Dart test failed: x'; exit 0 ;;
        none) echo 'OK (0 tests)'; exit 0 ;;
        crash) [ -e crashed ] || { touch crashed; echo 'Process crashed.'; exit 0; } ;;
      esac
    fi
    [ -z "$FAKE_ORDER" ] || until [ -e ordered ]; do :; done
    echo 'OK (1 test)' ;;
  'logcat -v raw'*) [ -z "$FAKE_ORDER" ] || { echo "$FAKE_ORDER"; touch ordered; } ;;
  *"svc power reboot"*) [ -n "$FAKE_NO_RESTART" ] || echo x >> restarts; exit 255 ;;
  *boot_id*) echo "boot $(cat restarts 2> /dev/null | wc -l)" ;;
  *boot_completed*) echo 1 ;;
  *"dumpsys package"*) [ -n "$FAKE_NO_PERMISSION" ] || echo 'android.permission.POST_NOTIFICATIONS: granted=true' ;;
esac
'''
PATROL = '''#!/bin/bash
echo "patrol $*" >> calls
[ "$FAKE_BUILD" != fails-once ] || [ -e built ] || { touch built; exit 1; }
'''


@unittest.skipIf(sys.platform == 'win32', 'needs bash and executable fakes')
class RunOfflineTest(unittest.TestCase):
    def run_script(self, extra_test='', **env):
        work = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, work)
        shutil.copytree(ROOT / FOLDER, work / FOLDER)
        with (work / FOLDER / 'reminders_test.dart').open('a', encoding='utf-8') as suite:
            suite.write(extra_test)
        (work / 'bin').mkdir()
        for name, body in (('adb', ADB), ('patrol', PATROL), ('sleep', '#!/bin/bash\n')):
            (work / 'bin' / name).write_text(body)
            (work / 'bin' / name).chmod(0o755)
        result = subprocess.run(
            ['bash', str(ROOT / 'tool/e2e/run_offline.sh')], cwd=work, capture_output=True, text=True,
            env={**os.environ, 'PATH': f"{work / 'bin'}:{os.environ['PATH']}",
                 'GITHUB_STEP_SUMMARY': str(work / 'summary'), **env})
        calls = (work / 'calls').read_text().splitlines()
        self.started = [c for c in calls if 'am instrument' in c]
        self.calls = calls
        self.output = result.stdout + result.stderr
        logs = work / 'build/e2e-offline'
        self.reports = [p.read_text() for p in sorted(logs.glob('junit/*.xml'))]
        self.retried = (logs / 'retried.txt').is_file()
        return result.returncode

    def count(self, title):
        return sum(title in call for call in self.started)

    def test_every_test_passes_once_with_a_restart_between_the_last_two(self):
        self.assertEqual(self.run_script(), 0)
        self.assertEqual([self.count(t) for t in (LOCKED, CALLED, SHOWN, BEFORE, AFTER)], [1] * 5)
        order = [i for i, c in enumerate(self.calls) if BEFORE in c or 'power reboot' in c or AFTER in c]
        self.assertIn('power reboot', self.calls[order[1]])
        self.assertEqual(len(self.reports), 5)
        self.assertEqual(sum('classname="hands_free_test.dart"' in r for r in self.reports), 2)
        build = next(c for c in self.calls if c.startswith('patrol build'))
        for file in ('hands_free_test', 'reminders_test'):
            self.assertIn(f'--target={FOLDER}/{file}.dart', build)
        self.assertNotIn('failure', ''.join(self.reports))
        self.assertFalse(self.retried)

    def test_what_a_test_asks_of_the_phone_is_done(self):
        self.run_script()
        without = self.calls  # each scenario also resets the phone
        for order, command in (('lock', 'shell input keyevent KEYCODE_SLEEP'),
                               ('wake', 'shell input keyevent KEYCODE_WAKEUP'),
                               ('unlock', 'shell wm dismiss-keyguard'),
                               ('call', 'emu gsm call 5550100'),
                               ('answer', 'shell input keyevent KEYCODE_CALL'),
                               ('hang up', 'emu gsm cancel 5550100')):
            with self.subTest(order):
                self.assertEqual(self.run_script(FAKE_ORDER=f'E2E_PHONE {order}'), 0)
                self.assertGreater(self.calls.count(command), without.count(command))

    def test_a_failed_dart_test_is_never_retried(self):
        self.assertEqual(self.run_script(FAKE_FAIL=AFTER, FAKE_HOW='dart'), 1)
        self.assertEqual(self.count(AFTER), 1)
        self.assertEqual(''.join(self.reports).count('<failure'), 1)
        self.assertFalse(self.retried)

    def test_a_crash_is_retried_once_and_reported(self):
        self.assertEqual(self.run_script(FAKE_FAIL=AFTER, FAKE_HOW='crash'), 0)
        self.assertEqual([self.count(BEFORE), self.count(AFTER)], [2, 2])
        self.assertNotIn('failure', ''.join(self.reports))
        self.assertTrue(self.retried)

    def test_a_test_that_did_not_run_is_a_failure(self):
        self.assertEqual(self.run_script(FAKE_FAIL=SHOWN, FAKE_HOW='none'), 1)
        self.assertEqual(self.count(SHOWN), 2)

    def test_a_phone_that_does_not_restart_never_starts_the_test_after_it(self):
        self.assertEqual(self.run_script(FAKE_NO_RESTART='1', E2E_RESTART_LIMIT='1'), 1)
        self.assertEqual([self.count(BEFORE), self.count(AFTER)], [2, 0])
        self.assertIn('the phone did not restart', self.output)

    def test_a_permission_lost_by_the_restart_never_starts_the_test_after_it(self):
        self.assertEqual(self.run_script(FAKE_NO_PERMISSION='1'), 1)
        self.assertEqual([self.count(BEFORE), self.count(AFTER)], [2, 0])
        self.assertIn('the phone forgot the notification permission', self.output)

    def test_a_failed_build_is_retried_once(self):
        self.assertEqual(self.run_script(FAKE_BUILD='fails-once'), 0)
        self.assertTrue(self.retried)

    def test_a_test_the_script_does_not_start_stops_it(self):
        self.assertEqual(self.run_script("\nvoid more() => patrolTest('x', ($) async {});\n"), 2)
        self.assertEqual(self.started, [])

    def test_a_real_phone_is_refused(self):
        self.assertEqual(self.run_script(FAKE_SERIAL='R5CT1234'), 2)
        self.assertEqual(self.calls, ['get-serialno'])


if __name__ == '__main__':
    unittest.main()
