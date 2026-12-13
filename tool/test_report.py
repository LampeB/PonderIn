#!/usr/bin/env python3
"""Write the CI test report: count, result and time of every test level.

Each CI job converts the raw output of its runner into one JSON report
(docs/tests/README.md, "Test report"); `merge` joins the reports of a run.

  flutter  <events.json>      Dart JSON reporter (`flutter test --file-reporter
                              json:<path>`), split by folder: unit, widget,
                              data, flow, golden.
  junit    <file.xml>...      JUnit XML: Deno (`deno test --junit-path`) or the
                              Android instrumentation reports of Patrol.
  merge    <report.json>...   One report from several.

Every subcommand writes the report given by `-o`. Stable test key:
`file|name|platform` (never a run id), so a test can be followed run after run.
Standard library only.
"""
import argparse
import datetime
import json
import os
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path, PurePosixPath

SCHEMA = 1
MESSAGE_LIMIT = 2000
# Pyramid order (docs/tests/README.md): the app's layers 1 to 6, then the backend.
LEVELS = ('unit', 'widget', 'data', 'flow', 'e2e', 'golden', 'server')
FLUTTER_FOLDERS = (
    ('test/unit/', 'unit'),
    ('test/seed/', 'unit'),
    ('test/widget/', 'widget'),
    ('test/golden/', 'golden'),
    ('test/integration/', 'data'),
    ('test/flows/', 'flow'),
)
STATUSES = ('passed', 'failed', 'skipped')
NO_RESULTS = 'no test results'
RUNNER_FAILED = 'runner failed'


def run_metadata() -> dict:
    """Where the report comes from, read from the GitHub Actions environment."""
    server = os.environ.get('GITHUB_SERVER_URL', '')
    repository = os.environ.get('GITHUB_REPOSITORY', '')
    run_id = os.environ.get('GITHUB_RUN_ID', '')
    url = f'{server}/{repository}/actions/runs/{run_id}' if server and repository and run_id else ''
    # On a pull request, GITHUB_SHA is the temporary merge commit: the workflow
    # passes the PR head as PR_HEAD_SHA, and GITHUB_HEAD_REF names its branch.
    return {
        'run_url': url,
        'workflow': os.environ.get('GITHUB_WORKFLOW', ''),
        'commit': os.environ.get('PR_HEAD_SHA') or os.environ.get('GITHUB_SHA', ''),
        'branch': os.environ.get('GITHUB_HEAD_REF') or os.environ.get('GITHUB_REF_NAME', ''),
        'generated_at': datetime.datetime.now(datetime.timezone.utc)
        .strftime('%Y-%m-%dT%H:%M:%SZ'),
    }


def short_message(text: str) -> str:
    text = (text or '').strip()
    return text if len(text) <= MESSAGE_LIMIT else text[:MESSAGE_LIMIT] + '…'


def make_test(level: str, platform: str, file: str, name: str, status: str,
              duration_ms: int, message: str = '') -> dict:
    test = {
        'key': f'{file}|{name}|{platform}',
        'level': level,
        'platform': platform,
        'file': file,
        'name': name,
        'status': status,
        'duration_ms': max(0, int(duration_ms)),
    }
    if status == 'failed' and message:
        test['message'] = short_message(message)
    return test


def no_results(level: str, platform: str, file: str, source: str) -> dict:
    """A failed entry for a runner that wrote nothing: a broken run is never empty."""
    return make_test(level, platform, file, NO_RESULTS, 'failed',
                     0, f'The runner wrote no result file ({source}): it stopped before the tests.')


def summarize(tests: list[dict]) -> list[dict]:
    """One line per level and platform, in pyramid order."""
    groups: dict[tuple[str, str], dict] = {}
    for test in tests:
        group = groups.setdefault((test['level'], test['platform']), {
            'level': test['level'], 'platform': test['platform'], 'tests': 0,
            'passed': 0, 'failed': 0, 'skipped': 0, 'duration_ms': 0,
        })
        group['tests'] += 1
        group[test['status']] += 1
        group['duration_ms'] += test['duration_ms']
    order = {level: index for index, level in enumerate(LEVELS)}
    lines = sorted(groups.values(),
                   key=lambda g: (order.get(g['level'], len(LEVELS)), g['level'], g['platform']))
    for line in lines:
        line['average_ms'] = round(line['duration_ms'] / line['tests']) if line['tests'] else 0
    return lines


def unique_keys(tests: list[dict]) -> list[dict]:
    """Name the 2nd, 3rd… test of the same key `name #2`, in run order.

    The suffix skips any key already taken, an input's own `#2` included.
    """
    taken: set[str] = set()
    for test in tests:
        name, count = test['name'], 1
        while test['key'] in taken:
            count += 1
            test['name'] = f'{name} #{count}'
            test['key'] = f"{test['file']}|{test['name']}|{test['platform']}"
        taken.add(test['key'])
    return tests


def with_runner_outcome(tests: list[dict], outcome: str, level: str, platform: str,
                        file: str, source: str) -> list[dict]:
    """A runner that did not succeed always shows a failure, even when its results do not.

    Any given outcome but `success` counts: `failure`, and `cancelled` for a job
    stopped by its timeout or replaced by a newer run.
    """
    if outcome and outcome != 'success' and not any(t['status'] == 'failed' for t in tests):
        tests.append(make_test(level, platform, file, RUNNER_FAILED, 'failed', 0,
                               f'The runner ended with "{outcome}" ({source}) but its results '
                               'show no failed test: see the CI log.'))
    return tests


def with_retry(tests: list[dict], reason: str) -> list[dict]:
    """Mark the tests of a suite whose first attempt failed and was retried once.

    The second attempt is the result; `retried` keeps why the first one failed,
    so a suite green on its second attempt shows as flaky, not as fixed."""
    reason = short_message(reason)
    if reason:
        for test in tests:
            test['retried'] = reason
    return tests


def report(tests: list[dict], sources: list[str], inputs: list[dict] | None = None) -> dict:
    tests = sorted(tests, key=lambda t: t['key'])
    data = {'schema': SCHEMA, **run_metadata(), 'sources': sorted(set(sources))}
    if inputs is not None:
        data['inputs'] = inputs
    return {**data, 'levels': summarize(tests), 'tests': tests}


def relative_path(path: str, root: Path) -> str:
    """A repository-relative POSIX path for a runner's file path or URL."""
    if path.startswith('file://'):
        path = path[len('file://'):]
    candidate = Path(path)
    if candidate.is_absolute():
        try:
            return candidate.resolve().relative_to(root.resolve()).as_posix()
        except ValueError:
            pass
    posix = PurePosixPath(path.replace('\\', '/')).as_posix()
    while posix.startswith('./'):
        posix = posix[2:]
    return posix


def flutter_level(file: str) -> str:
    for prefix, level in FLUTTER_FOLDERS:
        if file.startswith(prefix):
            return level
    return 'unit'


def from_flutter(events_path: Path, root: Path) -> list[dict]:
    if not events_path.is_file():
        return [no_results('unit', 'host', 'test/', events_path.name)]
    suites: dict[int, str] = {}
    started: dict[int, dict] = {}
    errors: dict[int, list[str]] = {}
    done: dict[int, dict] = {}
    tests: list[dict] = []
    ended: set[int] = set()
    finished = False
    cut = False
    for line in events_path.read_text(encoding='utf-8', errors='replace').splitlines():
        line = line.strip()
        if not line.startswith('{'):
            continue
        try:
            event = json.loads(line)
        except json.JSONDecodeError:
            # The runner was killed while writing: what it wrote still counts.
            cut = True
            break
        kind = event.get('type')
        if kind == 'done':
            finished = True
        elif kind == 'suite':
            suites[event['suite']['id']] = relative_path(event['suite']['path'] or '', root)
        elif kind == 'testStart':
            started[event['test']['id']] = {**event['test'], 'start': event.get('time', 0)}
        elif kind == 'error':
            errors.setdefault(event['testID'], []).append(event.get('error', ''))
            # An asynchronous error can arrive after testDone: it still fails the test.
            late = done.get(event['testID'])
            if late is not None:
                late['status'] = 'failed'
                late['message'] = short_message('\n'.join(errors[event['testID']]))
        elif kind == 'testDone':
            test = started.get(event['testID'])
            if test is None:
                continue
            ended.add(event['testID'])
            failed = event.get('result') in ('failure', 'error')
            # Hidden entries are the runner's own (loading, setUpAll):
            # kept only when they fail, since then the file's tests never ran.
            if event.get('hidden') and not failed:
                continue
            file = suites.get(test['suiteID'], '')
            name = runner_name(test, file)
            status = 'failed' if failed else 'skipped' if event.get('skipped') else 'passed'
            entry = make_test(flutter_level(file), 'host', file, name, status,
                              event.get('time', 0) - test['start'],
                              '\n'.join(errors.get(event['testID'], [])))
            done[event['testID']] = entry
            tests.append(entry)
    # A run stopped midway: its started tests never finished, and the runner
    # never wrote its final `done` event.
    for test_id, test in started.items():
        if test_id not in ended:
            file = suites.get(test['suiteID'], '')
            tests.append(make_test(flutter_level(file), 'host', file, runner_name(test, file),
                                   'failed', 0, 'Started but never finished: the run stopped.'))
    if cut or not finished:
        tests.append(no_results('unit', 'host', 'test/',
                                f'{events_path.name} {"cut short" if cut else "without its end"}'))
    return unique_keys(tests)


def runner_name(test: dict, file: str) -> str:
    """The runner's own `loading <path>` entry, named without the CI machine's path."""
    name = test['name']
    if not test.get('groupIDs') and name.startswith('loading ') and name.endswith(file):
        return f'loading {file}'
    return name


PATROL_CASE = re.compile(r'^runDartTest\[(.*)\]$')


def case_problem(case: ET.Element) -> str | None:
    problem = case.find('failure')
    if problem is None:
        problem = case.find('error')
    if problem is None:
        return None
    return problem.get('message') or problem.text or ''


def from_junit(paths: list[Path], level: str, platform: str, prefix: str,
               file_override: str, expect_results: bool) -> list[dict]:
    tests: list[dict] = []
    fallback = file_override or prefix or level
    if expect_results and not paths:
        return [no_results(level, platform, fallback, 'no JUnit file')]
    for path in paths:
        if not path.is_file():
            tests.append(no_results(level, platform, fallback, path.name))
            continue
        try:
            root = ET.parse(path).getroot()
        except ET.ParseError:
            tests.append(no_results(level, platform, fallback, f'{path.name} unreadable'))
            continue
        for suite in root.iter('testsuite'):
            cases = suite.findall('testcase')
            names = {case.get('name', '') for case in cases}
            # Deno writes each `t.step` as `parent > step`: part of its parent,
            # whose own failure only says "1 test step failed".
            step_errors: dict[str, list[str]] = {}
            for case in cases:
                name = case.get('name', '')
                parent = name.split(' > ', 1)[0]
                problem = case_problem(case)
                if ' > ' in name and parent in names and problem:
                    step_errors.setdefault(parent, []).append(f'{name}: {problem}')
            for case in cases:
                name = case.get('name', '')
                if ' > ' in name and name.rsplit(' > ', 1)[0] in names:
                    continue
                steps = step_errors.get(name, [])
                patrol = PATROL_CASE.match(name)
                if patrol:
                    name = patrol.group(1)
                if file_override:
                    file = file_override
                else:
                    file = relative_path(case.get('classname') or suite.get('name', ''), Path('.'))
                    file = f'{prefix.rstrip("/")}/{file}' if prefix else file
                problem = case_problem(case)
                if problem is not None:
                    status = 'failed'
                    message = '\n'.join([problem, *steps])
                elif case.find('skipped') is not None:
                    status, message = 'skipped', ''
                else:
                    status, message = 'passed', ''
                seconds = float(case.get('time') or 0)
                tests.append(make_test(level, platform, file, name, status,
                                       round(seconds * 1000), message))
    if expect_results and not tests:
        tests.append(no_results(level, platform, fallback, 'JUnit without test cases'))
    return unique_keys(tests)


def merge(paths: list[Path]) -> tuple[list[dict], list[str], list[dict]]:
    """Join reports; `inputs` keeps the run and commit each one comes from."""
    tests: list[dict] = []
    sources: list[str] = []
    inputs: list[dict] = []
    for path in paths:
        data = json.loads(path.read_text(encoding='utf-8'))
        if data.get('schema') != SCHEMA:
            raise SystemExit(f'{path}: unknown report schema {data.get("schema")!r}')
        tests.extend(data['tests'])
        sources.extend(data.get('sources', []))
        inputs.append({key: data.get(key, '') for key in
                       ('sources', 'run_url', 'workflow', 'commit', 'branch', 'generated_at')})
    return unique_keys(tests), sources, inputs


def write(data: dict, output: Path) -> None:
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(data, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
    for line in data['levels']:
        print(f"{line['level']}/{line['platform']}: {line['tests']} tests, "
              f"{line['passed']} passed, {line['failed']} failed, {line['skipped']} skipped, "
              f"{line['duration_ms'] / 1000:.1f} s")


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    commands = parser.add_subparsers(dest='command', required=True)
    flutter = commands.add_parser('flutter')
    flutter.add_argument('events', type=Path)
    flutter.add_argument('--root', type=Path, default=Path('.'))
    junit = commands.add_parser('junit')
    junit.add_argument('xml', type=Path, nargs='*')
    junit.add_argument('--level', required=True, choices=LEVELS)
    junit.add_argument('--platform', required=True)
    junit.add_argument('--prefix', default='', help='folder the JUnit file names are relative to')
    junit.add_argument('--file', default='', help='test file of every case (one Patrol target)')
    junit.add_argument('--expect-results', action='store_true',
                       help='no JUnit file at all is a failure, not an empty level')
    junit.add_argument('--retried', default='',
                       help='why the runner retried the suite once (tool/e2e/run.sh): '
                            'its tests are marked flaky when they pass')
    combined = commands.add_parser('merge')
    combined.add_argument('reports', type=Path, nargs='+')
    for command in (flutter, junit):
        command.add_argument('--runner-outcome', default='',
                             help="the runner step's outcome; 'failure' is never a green level")
    for command in (flutter, junit, combined):
        command.add_argument('-o', '--output', type=Path, required=True)
    args = parser.parse_args(argv)

    if args.command == 'flutter':
        tests = with_runner_outcome(from_flutter(args.events, args.root), args.runner_outcome,
                                    'unit', 'host', 'test/', 'flutter test')
        sources = ['flutter']
    elif args.command == 'junit':
        tests = from_junit(args.xml, args.level, args.platform, args.prefix, args.file,
                           args.expect_results)
        tests = with_runner_outcome(tests, args.runner_outcome, args.level, args.platform,
                                    args.file or args.prefix or args.level, f'{args.level}-{args.platform}')
        tests = with_retry(tests, args.retried)
        sources = [f'{args.level}-{args.platform}']
    else:
        tests, sources, inputs = merge(args.reports)
        write(report(tests, sources, inputs), args.output)
        return 0
    write(report(tests, sources), args.output)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
