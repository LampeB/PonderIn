"""Check the review-loop report table in a pull request description.

Every pull request to main carries one table of the independent agent review
(docs/pr-validation.md, "Tableau de revue"):

    | Relecteur | P1 (abc1234) | P2 (def5678) |
    |---|---|---|
    | Produit/contrat (Claude) | 1,2,0 | 0,0,1 |
    | Qualité code (Claude) | 0,0,0 | 0,0,0 |
    | Correction/tests (Claude) | 0,1,0 | 0,0,0 |
    | Sécurité/livraison (Claude) | 0,0,0 | 0,0,0 |

One row per reviewer profile and engine, one column per pass named after the
commit it read, and a cell X,Y,Z per report: Bloquants, Importants, other
comments. The PR can merge only when the last column reads the PR head and
holds no Bloquant and no Important.

Usage: check_review_report.py --head-sha <sha> (--body-file <path> | --body-env <name>)
Exits 0 when the table allows the merge, 1 otherwise, with one line per error.
"""

from __future__ import annotations

import argparse
import os
import re
import sys
import unicodedata
from dataclasses import dataclass, field

PROFILES = {
    'product': ('produit',),
    'quality': ('qualité', 'qualite'),
    'correctness': ('correction',),
    'security': ('sécurité', 'securite'),
}
PROFILE_LABELS = {
    'product': 'Produit/contrat',
    'quality': 'Qualité code',
    'correctness': 'Correction/tests',
    'security': 'Sécurité/livraison',
}
ENGINES = ('claude', 'codex')
MAX_PASSES_PER_CYCLE = 10

PASS_HEADER = re.compile(r'^P(\d+)\s*\(\s*`?([0-9a-f]{7,40})`?\s*\)$', re.IGNORECASE)
CELL = re.compile(r'^(\d+)\s*,\s*(\d+)\s*,\s*(\d+)$')
NOT_RUN = {'-', '—', '–'}
ENGINE_IN_LABEL = re.compile(r'\(([^()]*)\)\s*$')


@dataclass
class Report:
    errors: list[str] = field(default_factory=list)

    @property
    def ok(self) -> bool:
        return not self.errors


def split_row(line: str) -> list[str]:
    inner = line.strip()
    if inner.startswith('|'):
        inner = inner[1:]
    if inner.endswith('|'):
        inner = inner[:-1]
    return [cell.strip().strip('*').strip() for cell in inner.split('|')]


def visible_lines(body: str) -> list[str]:
    """Lines GitHub renders as text: no HTML comment, fenced or indented code."""
    body = unicodedata.normalize('NFC', body).replace('\r\n', '\n')
    body = re.sub(r'<!--.*?(-->|\Z)', '', body, flags=re.DOTALL)
    lines = []
    fence = None
    for line in body.split('\n'):
        stripped = line.lstrip()
        marker = re.match(r'(`{3,}|~{3,})', stripped)
        if fence:
            if marker and marker.group(1)[0] == fence[0] and len(marker.group(1)) >= len(fence):
                fence = None
            lines.append('')
            continue
        if marker and len(line) - len(stripped) < 4:
            fence = marker.group(1)
            lines.append('')
            continue
        if line.startswith('    ') or line.startswith('\t'):
            lines.append('')
            continue
        lines.append(line)
    return lines


def find_tables(body: str) -> list[list[list[str]]]:
    """Return every visible Markdown table whose first header cell is "Relecteur"."""
    tables = []
    lines = visible_lines(body)
    i = 0
    while i < len(lines):
        line = lines[i].strip()
        if line.startswith('|') and i + 1 < len(lines):
            header = split_row(line)
            separator = lines[i + 1].strip()
            if (header and header[0].lower() == 'relecteur'
                    and re.fullmatch(r'\|?\s*:?-{3,}:?\s*(\|\s*:?-{3,}:?\s*)*\|?', separator)):
                rows = [header]
                i += 2
                while i < len(lines) and lines[i].strip().startswith('|'):
                    rows.append(split_row(lines[i]))
                    i += 1
                tables.append(rows)
                continue
        i += 1
    return tables


def classify(label: str) -> tuple[str | None, str | None]:
    lowered = label.lower()
    profile = next((key for key, words in PROFILES.items()
                    if any(lowered.startswith(word) for word in words)), None)
    match = ENGINE_IN_LABEL.search(lowered)
    engine = match.group(1).strip() if match else None
    return profile, engine if engine in ENGINES else None


def check(body: str, head_sha: str) -> Report:
    report = Report()
    err = report.errors.append
    head_sha = head_sha.strip().lower()
    if not re.fullmatch(r'[0-9a-f]{40}', head_sha):
        err(f'head SHA is not a full commit id: {head_sha!r}')
        return report

    tables = find_tables(body or '')
    if not tables:
        err('no review table: add a table whose first column is "Relecteur" '
            '(see docs/pr-validation.md, "Tableau de revue")')
        return report
    if len(tables) > 1:
        err(f'{len(tables)} review tables found: keep exactly one')
        return report

    header, *rows = tables[0]
    passes = header[1:]
    if not passes:
        err('the review table has no pass column')
        return report

    numbers = []
    for title in passes:
        match = PASS_HEADER.match(title)
        if not match:
            err(f'pass column "{title}" must read "P<n> (<commit>)"')
            continue
        numbers.append((int(match.group(1)), match.group(2).lower()))
    if report.errors:
        return report

    # A cycle is a run of consecutive pass numbers starting at 1; P1 again
    # opens a new cycle (only the user may open one, docs/pr-validation.md).
    cycle_length = 0
    previous = 0
    for number, _ in numbers:
        if number == 1:
            cycle_length = 1
        elif number == previous + 1:
            cycle_length += 1
        else:
            err(f'pass P{number} follows P{previous}: number passes 1, 2, 3, ... '
                'and restart at P1 only for a new cycle')
        if cycle_length == MAX_PASSES_PER_CYCLE + 1:
            err(f'more than {MAX_PASSES_PER_CYCLE} passes in one cycle: '
                'the loop stops and a human decides')
        previous = number

    last_sha = numbers[-1][1]
    if not head_sha.startswith(last_sha):
        err(f'the last pass read {last_sha}, but the PR head is {head_sha[:12]}: '
            'run a new pass on the head commit')

    seen: dict[tuple[str, str], list[str]] = {}
    for row in rows:
        if not row or not row[0]:
            if any(cell for cell in row[1:]):
                err('a row without a reviewer name holds results: name it')
            continue
        profile, engine = classify(row[0])
        if profile is None or engine is None:
            err(f'row "{row[0]}" must name a profile and its engine, '
                'for example "Produit/contrat (Claude)"')
            continue
        if (profile, engine) in seen:
            err(f'row "{row[0]}" appears twice')
            continue
        cells = row[1:]
        if len(cells) != len(passes):
            err(f'row "{row[0]}" has {len(cells)} cells for {len(passes)} passes')
            continue
        seen[(profile, engine)] = cells

    engines = {engine for _, engine in seen} | {'claude'}
    for engine in sorted(engines):
        for profile in PROFILES:
            if (profile, engine) not in seen:
                err(f'missing row: {PROFILE_LABELS[profile]} ({engine.capitalize()})')
    if report.errors:
        return report

    for (profile, engine), cells in seen.items():
        label = f'{PROFILE_LABELS[profile]} ({engine.capitalize()})'
        for index, cell in enumerate(cells):
            title = passes[index]
            last = index == len(cells) - 1
            # "-": engine not run on that pass. Codex may skip the last pass
            # ("Codex non lancé"); the four Claude rows never may.
            if cell in NOT_RUN and (not last or engine == 'codex'):
                continue
            match = CELL.match(cell)
            if not match:
                expected = 'X,Y,Z' if last and engine == 'claude' else 'X,Y,Z or "-" when not run'
                err(f'{label}, {title}: "{cell}" must read {expected}')
                continue
            if last:
                blocking, important = int(match.group(1)), int(match.group(2))
                if blocking or important:
                    err(f'{label}, {title}: {blocking} Bloquant(s) and {important} '
                        'Important(s) left on the last pass')
    return report


def escape_command_data(text: str) -> str:
    """Escape text for a GitHub workflow command, as @actions/core does."""
    return text.replace('%', '%25').replace('\r', '%0D').replace('\n', '%0A')


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--head-sha', required=True)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument('--body-file')
    source.add_argument('--body-env')
    args = parser.parse_args(argv)
    if args.body_file:
        with open(args.body_file, encoding='utf-8') as handle:
            body = handle.read()
    else:
        body = os.environ.get(args.body_env, '')
    report = check(body, args.head_sha)
    if report.ok:
        print('Review table OK: the last pass reads the PR head with no '
              'Bloquant and no Important.')
        return 0
    for error in report.errors:
        print(f'::error title=Review table::{escape_command_data(error)}')
    return 1


if __name__ == '__main__':
    sys.exit(main())
