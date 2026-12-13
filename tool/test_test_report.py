"""Tests of tool/test_report.py on real runner outputs (Dart 3.14, Deno 2.9)."""
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_report  # noqa: E402

# `dart test --file-reporter json:` on two files and one that does not compile.
DART_EVENTS = '\n'.join(json.dumps(e) for e in [
    {"protocolVersion": "0.1.1", "type": "start", "time": 0},
    {"suite": {"id": 0, "platform": "vm", "path": "test/flows/broken_test.dart"}, "type": "suite", "time": 0},
    {"test": {"id": 1, "name": "loading test/flows/broken_test.dart", "suiteID": 0, "groupIDs": [],
              "metadata": {"skip": False}}, "type": "testStart", "time": 1},
    {"suite": {"id": 2, "platform": "vm", "path": "/repo/test/flows/b_test.dart"}, "type": "suite", "time": 5},
    {"test": {"id": 3, "name": "loading /repo/test/flows/b_test.dart", "suiteID": 2, "groupIDs": [],
              "metadata": {"skip": False}}, "type": "testStart", "time": 5},
    {"testID": 1, "error": "Failed to load \"test/flows/broken_test.dart\": Error: Expected ';'",
     "stackTrace": "", "isFailure": False, "type": "error", "time": 751},
    {"testID": 1, "result": "error", "skipped": False, "hidden": False, "type": "testDone", "time": 751},
    {"suite": {"id": 4, "platform": "vm", "path": "test/unit/a_test.dart"}, "type": "suite", "time": 752},
    {"testID": 3, "result": "success", "skipped": False, "hidden": True, "type": "testDone", "time": 847},
    {"test": {"id": 7, "name": "flow ok", "suiteID": 2, "groupIDs": [6], "metadata": {"skip": False}},
     "type": "testStart", "time": 850},
    {"testID": 7, "result": "success", "skipped": False, "hidden": False, "type": "testDone", "time": 858},
    {"test": {"id": 11, "name": "grp fails", "suiteID": 4, "groupIDs": [8, 9], "metadata": {"skip": False}},
     "type": "testStart", "time": 864},
    {"testID": 11, "error": "Expected: <2>\n  Actual: <1>\n", "stackTrace": "", "isFailure": True,
     "type": "error", "time": 871},
    {"testID": 11, "result": "failure", "skipped": False, "hidden": False, "type": "testDone", "time": 871},
    {"test": {"id": 12, "name": "grp skipped", "suiteID": 4, "groupIDs": [8, 9],
              "metadata": {"skip": True, "skipReason": "later"}}, "type": "testStart", "time": 872},
    {"testID": 12, "result": "success", "skipped": True, "hidden": False, "type": "testDone", "time": 873},
    {"test": {"id": 13, "name": "top level", "suiteID": 4, "groupIDs": [8], "metadata": {"skip": False}},
     "type": "testStart", "time": 873},
    {"testID": 13, "result": "success", "skipped": False, "hidden": False, "type": "testDone", "time": 905},
    {"test": {"id": 14, "name": "late error", "suiteID": 4, "groupIDs": [8], "metadata": {"skip": False}},
     "type": "testStart", "time": 905},
    {"testID": 14, "result": "success", "skipped": False, "hidden": False, "type": "testDone", "time": 906},
    {"testID": 14, "error": "This test failed after it had already completed.", "stackTrace": "",
     "isFailure": False, "type": "error", "time": 907},
    {"suite": {"id": 15, "platform": "vm", "path": "/repo/test/flows/c_test.dart"}, "type": "suite", "time": 908},
    {"test": {"id": 16, "name": "loading /repo/test/flows/c_test.dart", "suiteID": 15, "groupIDs": [],
              "metadata": {"skip": False}}, "type": "testStart", "time": 908},
    {"testID": 16, "error": "Failed to load", "stackTrace": "", "isFailure": False, "type": "error", "time": 909},
    {"testID": 16, "result": "error", "skipped": False, "hidden": False, "type": "testDone", "time": 909},
    {"success": False, "type": "done", "time": 909},
])

DENO_JUNIT = '''<?xml version="1.0" encoding="UTF-8"?>
<testsuites name="deno test" tests="5" failures="1" errors="0" time="0.005">
    <testsuite name="./_shared/a_test.ts" tests="5" disabled="1" errors="0" failures="1">
        <testcase name="passes" classname="./_shared/a_test.ts" time="0.002" line="1" col="6"></testcase>
        <testcase name="fails" classname="./_shared/a_test.ts" time="0.000" line="2" col="6">
            <failure message="Uncaught Error: boom">Error: boom</failure>
        </testcase>
        <testcase name="ignored" classname="./_shared/a_test.ts" time="0.000" line="3" col="6"><skipped/></testcase>
        <testcase name="steps" classname="./_shared/a_test.ts" time="0.001" line="4" col="6"></testcase>
        <testcase name="steps &gt; inner" classname="./_shared/a_test.ts" time="0.000" line="4" col="43"></testcase>
        <testcase name="broken step" classname="./_shared/a_test.ts" time="0.001" line="5" col="6">
            <failure message="1 test step failed">1 test step failed</failure>
        </testcase>
        <testcase name="broken step &gt; bad" classname="./_shared/a_test.ts" time="0.000" line="5" col="40">
            <failure message="Uncaught Error: x">Error: x</failure>
        </testcase>
    </testsuite>
</testsuites>
'''

ANDROID_JUNIT = '''<?xml version='1.0' encoding='UTF-8' ?>
<testsuite name="pl.leancode.patrol.MainActivityTest" tests="2" failures="1" errors="0" skipped="0" time="61.5">
  <testcase name="runDartTest[quiz_test Voice all-correct]" classname="pl.leancode.patrol.MainActivityTest" time="31.2" />
  <testcase name="runDartTest[quiz_test Voice all-wrong]" classname="pl.leancode.patrol.MainActivityTest" time="30.3">
    <failure>java.lang.AssertionError: Patrol finder found nothing</failure>
  </testcase>
</testsuite>
'''


class TestReport(unittest.TestCase):
    def setUp(self):
        self.dir = Path(tempfile.mkdtemp())
        environment = {'GITHUB_SERVER_URL': 'https://github.com', 'GITHUB_REPOSITORY': 'o/r',
                       'GITHUB_RUN_ID': '42', 'GITHUB_SHA': 'abc', 'GITHUB_REF_NAME': 'main',
                       'GITHUB_WORKFLOW': 'Tests',
                       # Set by GitHub on pull_request runs: never read from the CI running this suite.
                       'GITHUB_HEAD_REF': '', 'PR_HEAD_SHA': ''}
        patcher = mock.patch.dict(os.environ, environment)
        patcher.start()
        self.addCleanup(patcher.stop)

    def file(self, name, text):
        path = self.dir / name
        path.write_text(text, encoding='utf-8')
        return path

    def run_tool(self, *args):
        output = self.dir / 'out.json'
        self.assertEqual(test_report.main([*args, '-o', str(output)]), 0)
        return json.loads(output.read_text(encoding='utf-8'))

    def test_flutter_levels_statuses_and_times(self):
        events = self.file('events.json', DART_EVENTS)
        data = self.run_tool('flutter', str(events), '--root', '/repo')
        tests = {t['key']: t for t in data['tests']}
        self.assertEqual(set(tests), {
            'test/flows/broken_test.dart|loading test/flows/broken_test.dart|host',
            'test/flows/b_test.dart|flow ok|host',
            'test/unit/a_test.dart|grp fails|host',
            'test/unit/a_test.dart|grp skipped|host',
            'test/unit/a_test.dart|top level|host',
            'test/unit/a_test.dart|late error|host',
            'test/flows/c_test.dart|loading test/flows/c_test.dart|host',
        })
        late = tests['test/unit/a_test.dart|late error|host']
        self.assertEqual(late['status'], 'failed')
        self.assertIn('after it had already completed', late['message'])
        failed = tests['test/unit/a_test.dart|grp fails|host']
        self.assertEqual((failed['status'], failed['level'], failed['duration_ms']), ('failed', 'unit', 7))
        self.assertIn('Expected: <2>', failed['message'])
        self.assertEqual(tests['test/flows/broken_test.dart|loading test/flows/broken_test.dart|host']['status'],
                         'failed')
        self.assertEqual(tests['test/unit/a_test.dart|grp skipped|host']['status'], 'skipped')
        self.assertNotIn('message', tests['test/unit/a_test.dart|top level|host'])
        self.assertEqual(data['levels'], [
            {'level': 'unit', 'platform': 'host', 'tests': 4, 'passed': 1, 'failed': 2, 'skipped': 1,
             'duration_ms': 41, 'average_ms': 10},
            {'level': 'flow', 'platform': 'host', 'tests': 3, 'passed': 1, 'failed': 2, 'skipped': 0,
             'duration_ms': 759, 'average_ms': 253},
        ])
        self.assertEqual(data['run_url'], 'https://github.com/o/r/actions/runs/42')
        self.assertEqual((data['commit'], data['branch'], data['sources']), ('abc', 'main', ['flutter']))

    def test_flutter_folders(self):
        self.assertEqual([test_report.flutter_level(f) for f in (
            'test/unit/x_test.dart', 'test/seed/x_test.dart', 'test/widget/x_test.dart',
            'test/golden/x_test.dart', 'test/integration/x_test.dart', 'test/flows/x_test.dart',
            'test/root_example_test.dart')], ['unit', 'unit', 'widget', 'golden', 'data', 'flow', 'unit'])

    def test_deno_junit_folds_steps_into_their_test(self):
        xml = self.file('deno.xml', DENO_JUNIT)
        data = self.run_tool('junit', str(xml), '--level', 'server', '--platform', 'deno',
                             '--prefix', 'supabase/functions')
        self.assertEqual([(t['name'], t['status'], t['duration_ms']) for t in data['tests']], [
            ('broken step', 'failed', 1), ('fails', 'failed', 0), ('ignored', 'skipped', 0),
            ('passes', 'passed', 2), ('steps', 'passed', 1)])
        self.assertEqual(data['tests'][1]['file'], 'supabase/functions/_shared/a_test.ts')
        self.assertEqual(data['tests'][1]['message'], 'Uncaught Error: boom')
        self.assertEqual(data['tests'][0]['message'],
                         '1 test step failed\nbroken step > bad: Uncaught Error: x')
        self.assertEqual(data['sources'], ['server-deno'])

    def test_patrol_junit_uses_the_dart_test_name_and_target(self):
        xml = self.file('TEST-emulator.xml', ANDROID_JUNIT)
        data = self.run_tool('junit', str(xml), '--level', 'e2e', '--platform', 'android',
                             '--file', 'patrol_test/quiz_test.dart')
        self.assertEqual([t['key'] for t in data['tests']], [
            'patrol_test/quiz_test.dart|quiz_test Voice all-correct|android',
            'patrol_test/quiz_test.dart|quiz_test Voice all-wrong|android'])
        self.assertIn('found nothing', data['tests'][1]['message'])
        self.assertEqual(data['levels'][0]['duration_ms'], 61500)

    def test_a_retried_suite_keeps_why_on_each_test(self):
        xml = self.file('TEST-emulator.xml', ANDROID_JUNIT)
        args = ('junit', str(xml), '--level', 'e2e', '--platform', 'android',
                '--file', 'patrol_test/quiz_test.dart')
        data = self.run_tool(*args, '--retried', 'Gradle build failed')
        self.assertEqual([t['retried'] for t in data['tests']], ['Gradle build failed'] * 2)
        self.assertTrue(all('retried' not in t for t in self.run_tool(*args, '--retried', '')['tests']))
        self.assertTrue(all('retried' not in t for t in self.run_tool(*args)['tests']))
        # merge keeps the mark for the nightly page
        first = self.dir / 'e2e.json'
        test_report.main([*args, '--retried', 'timeout', '-o', str(first)])
        merged = self.run_tool('merge', str(first))
        self.assertEqual({t['retried'] for t in merged['tests']}, {'timeout'})

    def test_junit_without_files_is_an_empty_level(self):
        data = self.run_tool('junit', '--level', 'e2e', '--platform', 'android')
        self.assertEqual((data['tests'], data['levels']), ([], []))

    def test_a_run_without_results_is_a_failure(self):
        e2e = self.run_tool('junit', '--level', 'e2e', '--platform', 'android', '--expect-results',
                            '--file', 'patrol_test/quiz_test.dart')
        self.assertEqual([(t['key'], t['status']) for t in e2e['tests']],
                         [('patrol_test/quiz_test.dart|no test results|android', 'failed')])
        deno = self.run_tool('junit', str(self.dir / 'absent.xml'), '--level', 'server',
                             '--platform', 'deno', '--prefix', 'supabase/functions')
        self.assertEqual([(t['key'], t['status']) for t in deno['tests']],
                         [('supabase/functions|no test results|deno', 'failed')])
        self.assertIn('absent.xml', deno['tests'][0]['message'])
        flutter = self.run_tool('flutter', str(self.dir / 'absent.json'))
        self.assertEqual(flutter['levels'][0]['failed'], 1)
        self.assertEqual(flutter['tests'][0]['key'], 'test/|no test results|host')

    def test_a_failed_runner_with_green_results_is_a_failure(self):
        # Real Deno 2.9.6 output, exit code 1: a module that throws while
        # loading is left out; the other file has two tests named alike.
        xml = self.file('deno.xml', """<?xml version="1.0" encoding="UTF-8"?>
<testsuites name="deno test" tests="2" failures="0" errors="0" time="0.046">
    <testsuite name="./x_test.ts" tests="2" disabled="0" errors="0" failures="0">
        <testcase name="ok" classname="./x_test.ts" time="0.000" line="1" col="6"></testcase>
        <testcase name="ok" classname="./x_test.ts" time="0.000" line="1" col="33"></testcase>
    </testsuite>
</testsuites>
""")
        data = self.run_tool('junit', str(xml), '--level', 'server', '--platform', 'deno',
                             '--prefix', 'supabase/functions', '--runner-outcome', 'failure')
        self.assertEqual([(t['key'], t['status']) for t in data['tests']], [
            ('supabase/functions/x_test.ts|ok #2|deno', 'passed'),
            ('supabase/functions/x_test.ts|ok|deno', 'passed'),
            ('supabase/functions|runner failed|deno', 'failed')])
        green = self.run_tool('junit', str(xml), '--level', 'server', '--platform', 'deno',
                              '--runner-outcome', 'success')
        self.assertEqual(green['levels'][0]['failed'], 0)

    def test_a_runner_failure_already_shown_adds_nothing(self):
        events = self.file('events.json', DART_EVENTS)
        data = self.run_tool('flutter', str(events), '--root', '/repo', '--runner-outcome', 'failure')
        self.assertNotIn('runner failed', [t['name'] for t in data['tests']])

    def test_empty_or_cut_results_are_a_failure(self):
        empty = self.file('empty.xml', '<testsuites name="deno test" tests="0"></testsuites>')
        data = self.run_tool('junit', str(empty), '--level', 'server', '--platform', 'deno',
                             '--prefix', 'supabase/functions', '--expect-results')
        self.assertEqual([t['name'] for t in data['tests']], ['no test results'])
        cut = self.file('cut.xml', '<testsuites><testsuite name="a"><testcase name="x"')
        data = self.run_tool('junit', str(cut), '--level', 'server', '--platform', 'deno')
        self.assertEqual([t['name'] for t in data['tests']], ['no test results'])
        self.assertIn('cut.xml unreadable', data['tests'][0]['message'])
        events = self.file('cut.json', DART_EVENTS + '\n{"testID": 99, "res')
        data = self.run_tool('flutter', str(events), '--root', '/repo')
        self.assertIn('test/|no test results|host', [t['key'] for t in data['tests']])
        self.assertIn('test/flows/b_test.dart|flow ok|host', [t['key'] for t in data['tests']])

    def test_a_cancelled_run_is_never_green(self):
        # The file reporter writes as it goes: a job stopped by its timeout
        # leaves complete lines, no `done` event and a test never finished.
        partial = '\n'.join(DART_EVENTS.splitlines()[:11])  # up to "flow ok" done, then a start
        partial += '\n' + json.dumps({"test": {"id": 20, "name": "slow", "suiteID": 4, "groupIDs": [8],
                                               "metadata": {"skip": False}}, "type": "testStart", "time": 900})
        data = self.run_tool('flutter', str(self.file('partial.json', partial)), '--root', '/repo',
                             '--runner-outcome', 'cancelled')
        failed = {t['key'] for t in data['tests'] if t['status'] == 'failed'}
        self.assertIn('test/unit/a_test.dart|slow|host', failed)
        self.assertIn('test/|no test results|host', failed)
        empty = self.run_tool('flutter', str(self.file('empty.json', '')), '--runner-outcome', 'cancelled')
        self.assertEqual(empty['levels'][0]['failed'], len(empty['tests']))
        self.assertGreater(len(empty['tests']), 0)
        xml = self.file('deno.xml', DENO_JUNIT.replace('<failure message="Uncaught Error: boom">Error: boom</failure>', '')
                        .replace('<failure message="1 test step failed">1 test step failed</failure>', '')
                        .replace('<failure message="Uncaught Error: x">Error: x</failure>', ''))
        data = self.run_tool('junit', str(xml), '--level', 'server', '--platform', 'deno',
                             '--runner-outcome', 'cancelled')
        self.assertIn('cancelled', [t for t in data['tests'] if t['name'] == 'runner failed'][0]['message'])

    def test_only_the_runner_entry_is_renamed_loading(self):
        events = '\n'.join(json.dumps(e) for e in [
            {"suite": {"id": 0, "platform": "vm", "path": "/repo/test/widget/w_test.dart"}, "type": "suite"},
            {"test": {"id": 1, "name": "loading spinner shows", "suiteID": 0, "groupIDs": [2]},
             "type": "testStart", "time": 0},
            {"testID": 1, "result": "success", "skipped": False, "hidden": False, "type": "testDone", "time": 1},
            {"success": True, "type": "done", "time": 2}])
        data = self.run_tool('flutter', str(self.file('w.json', events)), '--root', '/repo')
        self.assertEqual([t['key'] for t in data['tests']], ['test/widget/w_test.dart|loading spinner shows|host'])

    def test_pull_request_head_wins_over_the_merge_commit(self):
        with mock.patch.dict(os.environ, {'PR_HEAD_SHA': 'head', 'GITHUB_HEAD_REF': 'feature'}):
            data = self.run_tool('junit', '--level', 'server', '--platform', 'deno')
        self.assertEqual((data['commit'], data['branch']), ('head', 'feature'))

    def test_merge_keeps_pyramid_order(self):
        flutter = self.file('flutter.json', '')
        deno = self.file('deno.json', '')
        test_report.main(['flutter', str(self.file('e.json', DART_EVENTS)), '--root', '/repo', '-o', str(flutter)])
        test_report.main(['junit', str(self.file('d.xml', DENO_JUNIT)), '--level', 'server',
                          '--platform', 'deno', '-o', str(deno)])
        data = self.run_tool('merge', str(deno), str(flutter))
        self.assertEqual([line['level'] for line in data['levels']], ['unit', 'flow', 'server'])
        self.assertEqual(len(data['tests']), 12)
        self.assertEqual(data['sources'], ['flutter', 'server-deno'])
        self.assertEqual([i['sources'] for i in data['inputs']], [['server-deno'], ['flutter']])
        self.assertEqual(data['inputs'][0]['run_url'], 'https://github.com/o/r/actions/runs/42')

    def test_merge_keeps_every_key_unique(self):
        first, second = self.dir / 'a.json', self.dir / 'b.json'
        for path in (first, second):
            test_report.main(['junit', str(self.file('d.xml', DENO_JUNIT)), '--level', 'server',
                              '--platform', 'deno', '-o', str(path)])
        data = self.run_tool('merge', str(first), str(second))
        keys = [t['key'] for t in data['tests']]
        self.assertEqual(len(keys), len(set(keys)))
        self.assertIn('_shared/a_test.ts|passes #2|deno', keys)

    def test_numbered_keys_never_collide(self):
        tests = [test_report.make_test('unit', 'host', 'f', name, 'passed', 0) for name in ('x', 'x #2', 'x')]
        keys = [t['key'] for t in test_report.unique_keys(tests)]
        self.assertEqual(keys, ['f|x|host', 'f|x #2|host', 'f|x #3|host'])

    def test_merge_refuses_an_unknown_schema(self):
        other = self.file('other.json', json.dumps({'schema': 99, 'tests': []}))
        with self.assertRaises(SystemExit):
            test_report.main(['merge', str(other), '-o', str(self.dir / 'x.json')])

    def test_long_messages_are_cut(self):
        test = test_report.make_test('unit', 'host', 'f', 'n', 'failed', 1, 'x' * 5000)
        self.assertEqual(len(test['message']), test_report.MESSAGE_LIMIT + 1)


if __name__ == '__main__':
    unittest.main()
