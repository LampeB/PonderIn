"""Tests of tool/e2e/retry.py and its use by tool/e2e/run.sh."""
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import retry  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
# The end of a real Patrol 4.4.0 log whose last scenario never started (13 December 2026).
LAST_NEVER_STARTED = """\x1b[1mTest summary:\x1b[0m
📝 Total: 4
✅ Successful: 4
❌ Failed: 0
⏩ Skipped: 0
✗ Failed to execute tests of apk with entrypoint test_bundle.dart on emulator-5554 (Gradle test execution failed with code 1) (229.3s)
Exception: Gradle test execution failed with code 1
"""
MAVEN_429 = """\tFAILURE: Build failed with an exception.
\t> Could not GET 'https://repo.maven.apache.org/maven2/x.pom'. Received status code 429 from server: Too Many Requests
\tBUILD FAILED in 20s
Exception: Gradle build failed with code 1
"""
DART_FAILURE = """📝 Total: 4
✅ Successful: 3
\x1b[31m❌ Failed: 1\x1b[0m
"""

# The app's own prints carry `❌` too; they are no failed scenario.
APP_LOG_THEN_CRASH = """I/flutter: [VAL] ❌ INCORRECT
""" + LAST_NEVER_STARTED
# A scenario red on its assertion (line format of a real Patrol 4.4.0 run of
# 5 December 2026), then the next one hangs: Patrol never prints its summary.
SCENARIO_THEN_HANG = """\x1b[A\x1b[K✅ Quiz — Voice all-correct → 100% \x1b[90m(/quiz_test.dart)\x1b[0m (22s)
\x1b[A\x1b[K❌ Quiz — Voice all-wrong → 0% \x1b[90m(/quiz_test.dart)\x1b[0m \x1b[90m(31s)\x1b[0m
🧪 quiz_test Quiz — Hands-free auto → 100%
"""


class Reason(unittest.TestCase):
    def test_infrastructure_failures_are_retried(self):
        self.assertEqual(retry.reason(LAST_NEVER_STARTED, 1),
                         'Patrol reported no failed scenario but the run failed')
        self.assertEqual(retry.reason(MAVEN_429, 1), 'Gradle build failed (Maven Central answered 429)')
        self.assertEqual(retry.reason('Exception: Gradle build failed with code 1', 1), 'Gradle build failed')
        self.assertEqual(retry.reason('✅ a scenario', 124), 'attempt stopped by its timeout')
        self.assertEqual(retry.reason('', 137), 'attempt stopped by its timeout')
        self.assertEqual(retry.reason('', 1), 'the run failed before any scenario result')
        self.assertEqual(retry.reason(APP_LOG_THEN_CRASH, 1),
                         'Patrol reported no failed scenario but the run failed')

    def test_a_failed_scenario_or_a_pass_is_never_retried(self):
        self.assertIsNone(retry.reason(DART_FAILURE, 1))
        # a scenario red on an assertion, then a hang: no summary, still no retry
        self.assertIsNone(retry.reason(SCENARIO_THEN_HANG, 124))
        self.assertIsNone(retry.reason(SCENARIO_THEN_HANG, 1))
        self.assertIsNone(retry.reason(DART_FAILURE + MAVEN_429, 124))
        self.assertIsNone(retry.reason(LAST_NEVER_STARTED, 0))


class RunScript(unittest.TestCase):
    """tool/e2e/run.sh with a fake `patrol` that fails as each case says."""

    def run_script(self, *attempts, target='patrol_test/quiz_test.dart'):
        folder = Path(tempfile.mkdtemp())
        self.addCleanup(lambda: subprocess.run(['rm', '-rf', str(folder)], check=False))
        bin_dir, temp = folder / 'bin', folder / 'temp'
        bin_dir.mkdir()
        temp.mkdir()
        (folder / 'count').write_text('0')
        # attempt n prints attempts[n-1][0] and exits attempts[n-1][1]
        cases = '\n'.join(f'  {n}) printf %s {repr(text)}; mkdir -p build/app/reports/androidTests; '
                          f'echo {n} > build/app/reports/androidTests/TEST-a.xml; exit {code} ;;'
                          for n, (text, code) in enumerate(attempts, 1))
        patrol = bin_dir / 'patrol'
        patrol.write_text(f'#!/usr/bin/env bash\nn=$(( $(cat {folder}/count) + 1 ))\necho $n > {folder}/count\n'
                          f'echo "$*" >> {folder}/calls\n'
                          f'case $n in\n{cases}\nesac\n')
        patrol.chmod(0o755)
        adb = bin_dir / 'adb'
        adb.write_text('#!/usr/bin/env bash\n[ "$1" = logcat ] && echo "device log after attempt"\nexit 0\n')
        adb.chmod(0o755)
        work = folder / 'work'
        (work / target).parent.mkdir(parents=True)
        (work / target).write_text('')
        (work / 'tool').symlink_to(ROOT / 'tool')
        env = {**os.environ, 'PATH': f'{bin_dir}:{os.environ["PATH"]}', 'RUNNER_TEMP': str(temp),
               'E2E_TARGET': target}
        done = subprocess.run(['bash', str(ROOT / 'tool/e2e/run.sh')], cwd=work, env=env,
                              capture_output=True, text=True)
        self.calls = (folder / 'calls').read_text().splitlines()
        note = temp / 'e2e-retry.txt'
        return (done.returncode, int((folder / 'count').read_text()),
                note.read_text().strip() if note.exists() else None, work)

    def test_a_pass_runs_once(self):
        self.assertEqual(self.run_script(('ok', 0))[:3], (0, 1, None))

    def test_only_a_suite_with_an_account_reads_the_private_file(self):
        self.run_script(('ok', 0))
        self.assertIn('--dart-define-from-file=patrol_test/e2e.env.json', self.calls[0])
        self.run_script(('ok', 0), target='patrol_test/accounts/auth_test.dart')
        self.assertIn('--dart-define-from-file=.env.json', self.calls[0])

    def test_a_failed_scenario_is_not_retried(self):
        status, runs, note, work = self.run_script((DART_FAILURE, 1), ('ok', 0))
        self.assertEqual((status, runs, note), (1, 1, None))
        self.assertTrue((work / 'build/e2e-device/attempt-1/logcat-device.txt').is_file())
        self.assertFalse((work / 'build/e2e-first-attempt').exists())

    def test_a_second_failure_keeps_its_status_and_device_log(self):
        status, runs, note, work = self.run_script(('', 124), (MAVEN_429, 3))
        self.assertEqual((status, runs, note), (3, 2, 'attempt stopped by its timeout'))
        self.assertTrue((work / 'build/e2e-device/attempt-2/logcat-device.txt').is_file())

    def test_an_infrastructure_failure_is_retried_once(self):
        status, runs, note, work = self.run_script((MAVEN_429, 1), ('ok', 0))
        self.assertEqual((status, runs, note), (0, 2, 'Gradle build failed (Maven Central answered 429)'))
        # the first attempt's reports are kept apart, the second one is the result
        first = work / 'build/e2e-first-attempt/build/app/reports/androidTests/TEST-a.xml'
        self.assertEqual(first.read_text().strip(), '1')
        self.assertEqual((work / 'build/app/reports/androidTests/TEST-a.xml').read_text().strip(), '2')
        # the device log of the failed attempt is kept, none for the green one
        self.assertIn('device log', (work / 'build/e2e-device/attempt-1/logcat-device.txt').read_text())
        self.assertFalse((work / 'build/e2e-device/attempt-2').exists())
        # never a third attempt
        self.assertEqual(self.run_script((LAST_NEVER_STARTED, 1), (LAST_NEVER_STARTED, 1), ('ok', 0))[:2], (1, 2))


if __name__ == '__main__':
    unittest.main()
