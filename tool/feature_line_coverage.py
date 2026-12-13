#!/usr/bin/env python3
"""Line coverage by feature, read from the host suite's lcov report.

The code of each feature of the behaviour catalogue is listed in
docs/tests/feature-code.toml. For each feature this prints, in four groups,
the share of its lines that the host suite runs:

- logic: lib/core and lib/domain, target 95 %;
- services: lib/services (audio, speech, quiz orchestration, reminders),
  target 90 %, as in docs/tests/writing-tests.md;
- screens: lib/presentation, lib/app.dart and lib/main.dart, target 90 %;
- data: lib/data, target 90 %.

A mapped file that no test loads is absent from the report: its lines are
unknown, so its group is shown as incomplete, never as a share of the target.

Thomas's decision of 6 December 2026: these targets are displayed first and
become blocking once the gaps are closed. Until then the script fails only on
a missing report or a map that names no file, never on a number.

  python3 tool/feature_line_coverage.py [--lcov coverage/lcov.info]

The table goes to standard output and, in GitHub Actions, to the job summary.
Generated code and the Drift table declarations are left out, as in
tool/check-coverage.ps1. Standard library only.
"""
import argparse
import math
import os
import re
import sys
import tomllib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MAP = ROOT / 'docs' / 'tests' / 'feature-code.toml'
CATALOGUE = ROOT / 'docs' / 'tests' / 'behaviours.md'

# (key, title, target in %), in display order.
GROUPS = [('logic', 'Logic', 95), ('services', 'Services', 90), ('screens', 'Screens', 90), ('data', 'Data', 90)]


def group_of(path):
    """The group of a lib/ file, or None for code left out of the measure."""
    if re.search(r'\.(g|freezed)\.dart$', path) or path.startswith('lib/data/datasources/local/tables/'):
        return None
    if path.startswith(('lib/core/', 'lib/domain/')):
        return 'logic'
    if path.startswith('lib/services/'):
        return 'services'
    if path.startswith('lib/data/'):
        return 'data'
    if path.startswith('lib/presentation/') or path.count('/') == 1:
        return 'screens'
    return None


def pattern_regex(pattern):
    """A glob where `**` crosses folders and `*` stays inside one."""
    out = ''
    i = 0
    while i < len(pattern):
        if pattern.startswith('**', i):
            out += '.*'
            i += 2
        elif pattern[i] == '*':
            out += '[^/]*'
            i += 1
        else:
            out += re.escape(pattern[i])
            i += 1
    return re.compile(out + r'\Z')


def read_lcov(text):
    """{lib/ path: (lines, lines run)} of an lcov report."""
    files = {}
    path = None
    for line in text.splitlines():
        if line.startswith('SF:'):
            raw = line[3:].replace('\\', '/')
            index = raw.find('lib/')
            path = raw[index:] if index >= 0 else raw
            files.setdefault(path, [0, 0])
        elif line.startswith('DA:') and path is not None:
            files[path][0] += 1
            if int(line[3:].split(',')[1]) > 0:
                files[path][1] += 1
        elif line == 'end_of_record':
            path = None
    return {p: tuple(v) for p, v in files.items()}


def read_titles(catalogue_text):
    return dict(re.findall(r'(?m)^##\s+(\d+)\.\s+(.+?)\s*$', catalogue_text))


def measure(features, lib_files, lcov):
    """Per feature and group: lines, lines run, files absent from the report.

    Returns (rows, problems, outside): rows maps a feature number to
    {group: [lines, run, absent]}; problems lists patterns that name no file;
    outside lists measured files that no feature names.
    """
    measured = sorted(f for f in lib_files if group_of(f))
    named = set()
    rows = {}
    problems = []
    for number, patterns in features.items():
        totals = {key: [0, 0, 0] for key, _, _ in GROUPS}
        files = set()
        for pattern in patterns:
            regex = pattern_regex(pattern)
            hits = [f for f in lib_files if regex.match(f)]
            if not hits:
                problems.append(f'feature {number}: "{pattern}" names no file under lib/')
            files.update(f for f in hits if group_of(f))
        for path in sorted(files):
            total = totals[group_of(path)]
            if path in lcov:
                total[0] += lcov[path][0]
                total[1] += lcov[path][1]
            else:
                total[2] += 1
        named |= files
        rows[number] = totals
    outside = [f for f in measured if f not in named]
    return rows, problems, outside


def cell(lines, run, absent, target):
    """A cell of the table. A file that no test loads is absent from lcov, so
    its lines are unknown: the share is then marked incomplete and never
    compared with the target."""
    if not lines and not absent:
        return '-'
    # Rounded down, so a share just under the target never shows as the target.
    share = f'{math.floor(1000 * run / lines) / 10:.1f} % ({run}/{lines})' if lines else 'no line run'
    if absent:
        return (f'incomplete: {absent} file{"s" if absent > 1 else ""} never loaded'
                + (f'; loaded files {share}' if lines else ''))
    return share + (' below' if 100 * run / lines < target else '')


def report(rows, titles, outside, lcov, problems):
    lines = ['### Line coverage by feature (displayed, not blocking yet)', '',
             'Targets: ' + ', '.join(f'{title.lower()} {target} %' for _, title, target in GROUPS)
             + '. Code of each feature: `docs/tests/feature-code.toml`.', '',
             '| # | Feature | ' + ' | '.join(f'{title} ({target} %)' for _, title, target in GROUPS) + ' |',
             '|---|---|' + '---|' * len(GROUPS)]
    for number in sorted(rows, key=int):
        cells = [cell(*rows[number][key], target) for key, _, target in GROUPS]
        lines.append(f'| {number} | {titles.get(number, "?")} | ' + ' | '.join(cells) + ' |')
    if outside:
        run = sum(lcov.get(f, (0, 0))[1] for f in outside)
        total = sum(lcov.get(f, (0, 0))[0] for f in outside)
        lines += ['', f'Outside the V1 features (accounts, sharing, purchases, test tools...): '
                      f'{len(outside)} files, {run}/{total} lines run.']
    for problem in problems:
        lines.append(f'- ERROR: {problem}')
    return '\n'.join(lines)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--lcov', default='coverage/lcov.info')
    parser.add_argument('--map', default=str(MAP))
    parser.add_argument('--catalogue', default=str(CATALOGUE))
    parser.add_argument('--root', default=str(ROOT), help='folder holding lib/')
    args = parser.parse_args(argv)

    lcov_path = Path(args.lcov)
    if not lcov_path.exists():
        print(f'Coverage report not found: {lcov_path}', file=sys.stderr)
        return 1
    with open(args.map, 'rb') as handle:
        features = tomllib.load(handle)['features']
    titles = read_titles(Path(args.catalogue).read_text(encoding='utf-8'))
    root = Path(args.root)
    lib_files = sorted(p.relative_to(root).as_posix() for p in (root / 'lib').rglob('*.dart'))
    lcov = read_lcov(lcov_path.read_text(encoding='utf-8'))
    rows, problems, outside = measure(features, lib_files, lcov)
    problems += [f'feature {n}: no `## {n}.` section in the catalogue' for n in features if n not in titles]
    problems += [f'feature {n}: no code listed in {Path(args.map).name}' for n in titles if n not in features]
    text = report(rows, titles, outside, lcov, problems)
    print(text)
    summary = os.environ.get('GITHUB_STEP_SUMMARY')
    if summary:
        with open(summary, 'a', encoding='utf-8') as handle:
            handle.write(text + '\n')
    return 1 if problems else 0


if __name__ == '__main__':
    sys.exit(main())
