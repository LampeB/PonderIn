#!/usr/bin/env python3
"""Run the Edge function tests with coverage and enforce the backend floors.

Floors (docs/tests/writing-tests.md §1.1 and docs/tests/backend-inventory.md):
- B1, shared server code (`_shared/`): line floor.
- B2, the deployable functions' own folders: line floor for all of them and
  for each one, and every function
  listed in deployable-functions.json keeps its refusal test (list 7/7).
- Critical server files: 95 % of lines, file by file.
"""
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FUNCTIONS = ROOT / 'supabase' / 'functions'

# "Measured − 0.5" floors, raised by each lot until they reach the 90 % target.
B1_FLOOR = 90.0
B2_FLOOR = 90.0
CRITICAL_FLOOR = 95.0
CRITICAL_FILES = (
    '_shared/request_limits.ts',
    '_shared/provider_gate.ts',
    '_shared/fetch_without_redirects.ts',
    'seed-audio-publish/authorization.ts',
)
# Test-only helpers that ship in `_shared/` but are not server code.
TEST_HELPERS = {'_shared/redirect_fixture.ts'}
REFUSAL_TESTS = FUNCTIONS / '_shared' / 'handler_refusals_test.ts'


def run(*args: str, **kwargs) -> subprocess.CompletedProcess:
    return subprocess.run(args, cwd=FUNCTIONS, check=True, **kwargs)


def measure() -> dict[str, tuple[int, int]]:
    """Return {path relative to functions/: (covered lines, lines)}."""
    with tempfile.TemporaryDirectory() as profile:
        locked = ('--config', 'deno.json', '--frozen')
        run('deno', 'test', *locked, '--allow-env', f'--coverage={profile}',
            '_shared')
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
            if not p.name.endswith('_test.ts')
            and p.relative_to(FUNCTIONS).as_posix() not in TEST_HELPERS)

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

    refusals = REFUSAL_TESTS.read_text(encoding='utf-8')
    listed = [name for name in deployable if name in refusals]
    rows.append(f'| B2 list (refusal or 410 test) | {len(listed)}/'
                f'{len(deployable)} | | {len(deployable)}/{len(deployable)} |')
    failures.extend(f'B2 list: {name} has no test in {REFUSAL_TESTS.name}'
                    for name in deployable if name not in listed)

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
