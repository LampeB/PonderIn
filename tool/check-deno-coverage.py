#!/usr/bin/env python3
"""Run the Edge function tests with coverage and enforce the backend floors.

Floors (docs/tests/writing-tests.md §1.1 and docs/tests/backend-inventory.md):
- B1, shared server code (`_shared/`): line floor.
- B2, the deployable functions' own folders: line floor for all of them and
  for each one. List B2 (each function listed in deployable-functions.json
  keeps its refusal test, 7/7) is a Deno test in handler_refusals_test.ts, so
  this run fails when the list loses a function.
- Critical server files: 95 % of lines, file by file.

With DENO_JUNIT_PATH (CI), the tests also write their JUnit results there and
deno's own exit code to `<DENO_JUNIT_PATH>.exit`, read by the server test
report step of pr-validation.yml (docs/tests/README.md, "Test report").

The Deno tests also run in deploy-edge-functions.py, on purpose: a deployment
must not depend on this CI-only check.
"""
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FUNCTIONS = ROOT / 'supabase' / 'functions'

# writing-tests.md §1.1: a layer below its target gets "measured − 0.5",
# raised by each lot; a layer at or above it gets the target. B1 and B2 are
# above 90 % since lot S1. Critical files keep a fixed 95 % floor.
B1_FLOOR = 90.0
B2_FLOOR = 90.0
CRITICAL_FLOOR = 95.0
CRITICAL_FILES = (
    '_shared/request_limits.ts',
    '_shared/provider_gate.ts',
    '_shared/fetch_without_redirects.ts',
    'seed-audio-publish/authorization.ts',
)
# Test-only helpers in `_shared/` are named `*_fixture.ts`: not server code.
TEST_SUFFIXES = ('_test.ts', '_fixture.ts')


def run(*args: str, check: bool = True, **kwargs) -> subprocess.CompletedProcess:
    return subprocess.run(args, cwd=FUNCTIONS, check=check, **kwargs)


def measure() -> dict[str, tuple[int, int]]:
    """Return {path relative to functions/: (covered lines, lines)}."""
    with tempfile.TemporaryDirectory() as profile:
        locked = ('--config', 'deno.json', '--frozen')
        # DENO_JUNIT_PATH (CI): also write the results for tool/test_report.py.
        # Its `.exit` file keeps deno's exit code apart from the floors' result.
        junit = os.environ.get('DENO_JUNIT_PATH')
        report = (f'--junit-path={Path(junit).resolve()}',) if junit else ()
        tests = run('deno', 'test', *locked, '--allow-env', f'--coverage={profile}',
                    *report, '_shared', check=False)
        if junit:
            Path(f'{junit}.exit').write_text(f'{tests.returncode}\n', encoding='utf-8')
        tests.check_returncode()
        lcov = run('deno', 'coverage', '--lcov', profile,
                   capture_output=True, text=True).stdout
    files: dict[str, tuple[int, int]] = {}
    current = None
    for line in lcov.splitlines():
        if line.startswith('SF:'):
            current = Path(line[3:]).resolve().relative_to(FUNCTIONS).as_posix()
            files[current] = (0, 0)
        elif line.startswith('DA:') and current is not None:
            hits = int(line[3:].split(',')[1])
            covered, total = files[current]
            files[current] = (covered + (hits > 0), total + 1)
    return files


def percent(covered: int, total: int) -> float:
    return 100.0 * covered / total if total else 100.0


def main() -> int:
    deployable = json.loads((FUNCTIONS / 'deployable-functions.json')
                            .read_text(encoding='utf-8'))
    files = measure()
    failures: list[str] = []
    rows: list[str] = []

    def layer(name: str, sources: list[str], floor: float) -> None:
        missing = [s for s in sources if s not in files]
        failures.extend(f'{s} is never loaded by a test' for s in missing)
        covered = sum(files[s][0] for s in sources if s in files)
        total = sum(files[s][1] for s in sources if s in files)
        value = percent(covered, total)
        rows.append(f'| {name} | {covered}/{total} | {value:.1f} % | {floor:.1f} % |')
        if value < floor:
            failures.append(f'{name}: {value:.1f} % of lines, floor {floor:.1f} %')

    def sources(folder: str) -> list[str]:
        return sorted(
            p.relative_to(FUNCTIONS).as_posix()
            for p in (FUNCTIONS / folder).glob('*.ts')
            if not p.name.endswith(TEST_SUFFIXES))

    layer('B1 shared server code', sources('_shared'), B1_FLOOR)
    layer('B2 deployable functions',
          [s for name in deployable for s in sources(name)], B2_FLOOR)
    for name in deployable:
        layer(f'— `{name}`', sources(name), B2_FLOOR)
    for critical in CRITICAL_FILES:
        covered, total = files.get(critical, (0, 0))
        value = percent(covered, total) if critical in files else 0.0
        rows.append(f'| critical `{critical}` | {covered}/{total} | '
                    f'{value:.1f} % | {CRITICAL_FLOOR:.1f} % |')
        if value < CRITICAL_FLOOR:
            failures.append(f'{critical}: {value:.1f} % of lines, '
                            f'floor {CRITICAL_FLOOR:.1f} %')


    summary = '\n'.join([
        '### Edge function coverage (lines)', '',
        '| Scope | Lines | Coverage | Floor |', '|---|---|---|---|', *rows, '',
        *(f'- ❌ {failure}' for failure in failures),
    ]) + '\n'
    print(summary)
    if os.environ.get('GITHUB_STEP_SUMMARY'):
        with open(os.environ['GITHUB_STEP_SUMMARY'], 'a', encoding='utf-8') as out:
            out.write(summary)
    return 1 if failures else 0


if __name__ == '__main__':
    sys.exit(main())
