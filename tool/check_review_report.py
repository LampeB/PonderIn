"""Check the review-loop report table in a pull request description.

Every pull request to main opens its description with one table of the
independent agent review (docs/pr-validation.md, "Tableau de revue"); only
blank lines and comments alone on their line may come before it:

    | Relecteur | P1 (<40-char id>) | P2 (<40-char id>) | P3 (<same id>) |
    |---|---|---|---|
    | Produit/contrat (Claude) | 1,2,0 | 0,0,1 | 0,0,0 |
    | Qualité code (Claude) | 0,0,0 | 0,0,0 | 0,0,2 |
    | Correction/tests (Claude) | 0,1,0 | 0,0,0 | 0,0,0 |
    | Sécurité/livraison (Claude) | 0,0,0 | 0,0,0 | 0,0,0 |
    | Produit/contrat (Codex) | 0,1,0 | 0,0,0 | 0,0,0 |
    | Qualité code (Codex) | 0,0,0 | 0,0,0 | 0,0,0 |
    | Correction/tests (Codex) | 0,0,0 | 0,0,0 | 0,0,0 |
    | Sécurité/livraison (Codex) | 0,0,0 | 0,0,0 | 0,0,0 |

One row per reviewer profile and engine (Claude and Codex), one column per
pass named after the full id of the commit it read (40 hex characters,
compared exactly), and a cell X,Y,Z per report:
Bloquants, Importants, other comments. The PR can merge only after two clean
passes in a row on its head (Thomas's rule of 8 December): the last two
columns are consecutive passes of one cycle, both read the PR head, both hold
the eight verdicts (four Claude, four Codex) and neither holds a Bloquant or
an Important. No pass of the current cycle on the head holds one either: a
finding on the final commit is fixed by a new commit, or a human opens a new
cycle; running the reviewers again until two passes come back clean is not
allowed. Only Thomas opens a cycle: cycle k (k >= 2, the k-th P1 of the
table) needs the label review-cycle-k on the PR, added by the repository
owner (--cycle-events-file: the PR's issue events from the GitHub API).

Usage: check_review_report.py --head-sha <sha> (--body-file <path> | --body-env <name>)
       [--cycle-events-file <path> --owner <login>]
Exits 0 when the table allows the merge, 1 otherwise, with one line per error.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import unicodedata
from dataclasses import dataclass, field

# Canonical row label of each profile, then the same label without accents
# (compared without case, spaces around "/" or the engine in parentheses).
PROFILES = {
    'product': ('Produit/contrat',),
    'quality': ('Qualité code', 'Qualite code'),
    'correctness': ('Correction/tests',),
    'security': ('Sécurité/livraison', 'Securite/livraison'),
}
PROFILE_LABELS = {key: names[0] for key, names in PROFILES.items()}
ENGINES = ('claude', 'codex')
MAX_PASSES_PER_CYCLE = 10

# The full commit id, compared exactly: a prefix could name another commit.
PASS_HEADER = re.compile(r'^P([1-9][0-9]*)\s*\(\s*`?([0-9a-f]{40})`?\s*\)$', re.IGNORECASE)
CELL = re.compile(r'^([0-9]+)\s*,\s*([0-9]+)\s*,\s*([0-9]+)$')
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
    return [unbold(cell.strip()) for cell in inner.split('|')]


# Only plain text or one balanced bold, **x** or __x__: anything else (*x,
# x*, ***x***) stays as written and fails the cell or label check.
BOLD = re.compile(r'(\*\*|__)(?![*_\s])(.*?)(?<![*_\s])\1')


def unbold(cell: str) -> str:
    match = BOLD.fullmatch(cell)
    return match.group(2) if match else cell


# The review table opens the description: before it, only blank lines and
# comments alone on their line (the attribution) are allowed. Every Markdown
# or HTML construct that could hide or fold the table (code fences, <details>,
# lists, quotes, multi-line comments...) is thereby refused without parsing
# it: the check fails closed (docs/pr-validation.md, "Tableau de revue").
WHOLE_LINE_COMMENT = re.compile(r' {0,3}<!--(?!-?>)(?:(?!--).)*-->[ \t]*')
HTML_START = re.compile(r'<(?:[A-Za-z][A-Za-z0-9-]*(?=[\s/>]|$)|/[A-Za-z]|[?!])')
SEPARATOR = re.compile(r'\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)*\|?')
NOT_FIRST_HINT = ('the review table must open the description: only blank lines and '
                  'comments alone on their line (<!-- ... -->) may come before it, with '
                  'every line of the table starting with "|" (see docs/pr-validation.md, '
                  '"Tableau de revue")')
SEVERAL_TABLES_HINT = ('another line holds "Relecteur" and "|" (a second table, an example '
                       'in code, a quote...): keep exactly one review table, and no other '
                       'line naming "Relecteur" next to a "|"')


def is_blank(line: str) -> bool:
    """Blank as CommonMark says: spaces and tabs only (not a no-break space)."""
    return line.strip(' \t') == ''


def is_review_header(line: str) -> bool:
    cells = split_row(line)
    return bool(cells) and cells[0].casefold() == 'relecteur'


def find_table(body: str, errors: list[str]) -> list[list[str]] | None:
    """Return the review table that opens the description, rows of cells.

    The source is read as written: no Markdown is interpreted. The table is
    the first line that is neither blank nor a comment alone on its line; it
    starts with "| Relecteur", every line starts with "|" in column 0, it
    holds no HTML or comment, and a blank line (or the end) follows it.
    Any other line holding "Relecteur" and "|" refuses the description.
    Reasons to refuse are appended to `errors`; None means no table was read.
    """
    lines = unicodedata.normalize('NFC', body).replace('\r\n', '\n').replace('\r', '\n').split('\n')
    i = 0
    while i < len(lines) and (is_blank(lines[i]) or WHOLE_LINE_COMMENT.fullmatch(lines[i])):
        i += 1
    if (i + 1 >= len(lines) or not lines[i].startswith('|') or not is_review_header(lines[i])
            or not lines[i + 1].startswith('|') or not SEPARATOR.fullmatch(lines[i + 1].strip(' \t'))
            or len(split_row(lines[i + 1])) != len(split_row(lines[i]))):
        errors.append(f'no review table: {NOT_FIRST_HINT}')
        return None
    start = i
    i += 2
    while i < len(lines) and lines[i].startswith('|'):
        i += 1
    if any(HTML_START.search(lines[k]) or '<!--' in lines[k] for k in range(start, i)):
        errors.append('the review table holds HTML or a comment: write it in plain Markdown')
    # GitHub keeps reading table rows until a blank line, even without "|".
    if i < len(lines) and not is_blank(lines[i]):
        errors.append(f'line "{lines[i].strip()[:60]}" is glued to the review table and '
                      'shows as a row on GitHub: leave a blank line after the table')
    if any('|' in line and 'relecteur' in line.casefold()
           for k, line in enumerate(lines) if k != start):
        errors.append(SEVERAL_TABLES_HINT)
    return [split_row(lines[start])] + [split_row(lines[k]) for k in range(start + 2, i)]


def normalise_name(name: str) -> str:
    return re.sub(r'\s*/\s*', '/', re.sub(r'\s+', ' ', name.strip())).casefold()


def classify(label: str) -> tuple[str | None, str | None]:
    match = ENGINE_IN_LABEL.search(label)
    engine = match.group(1).strip().casefold() if match else None
    name = normalise_name(label[:match.start()] if match else label)
    profile = next((key for key, names in PROFILES.items()
                    if name in {normalise_name(n) for n in names}), None)
    return profile, engine if engine in ENGINES else None


CYCLE_LABEL = re.compile(r'^review-cycle-([1-9][0-9]*)$')


def authorized_cycles(events: list, owner: str) -> set[int]:
    """Cycles whose label review-cycle-k the owner added and nobody removed since.

    events: the PR's issue events, oldest first (GET /repos/{o}/{r}/issues/{n}/events).
    """
    last: dict[int, bool] = {}
    for event in events:
        if not isinstance(event, dict) or event.get('event') not in ('labeled', 'unlabeled'):
            continue
        match = CYCLE_LABEL.match(str((event.get('label') or {}).get('name', '')))
        if not match:
            continue
        actor = str((event.get('actor') or {}).get('login', ''))
        cycle = int(match.group(1))
        # Removed by anyone, the authorization ends; only the owner grants it.
        last[cycle] = event['event'] == 'labeled' and actor.casefold() == owner.casefold() != ''
    return {cycle for cycle, granted in last.items() if granted}


def check(body: str, head_sha: str, cycles_allowed: set[int] | frozenset = frozenset()) -> Report:
    report = Report()
    err = report.errors.append
    head_sha = head_sha.strip().lower()
    if not re.fullmatch(r'[0-9a-f]{40}', head_sha):
        err(f'head SHA is not a full commit id: {head_sha!r}')
        return report

    found = find_table(body or '', report.errors)
    if report.errors:
        return report

    header, *rows = found
    passes = header[1:]
    if not passes:
        err('the review table has no pass column')
        return report

    numbers = []
    for title in passes:
        match = PASS_HEADER.match(title)
        if not match:
            err(f'pass column "{title}" must read "P<n> (<commit>)", with the full commit id '
                '(40 hex characters)')
            continue
        numbers.append((int(match.group(1)), match.group(2).lower()))
    if report.errors:
        return report

    # A cycle is a run of consecutive pass numbers starting at 1; P1 again
    # opens a new cycle, which only Thomas may open (docs/pr-validation.md):
    # cycle k >= 2 needs his label review-cycle-k on the PR.
    cycle_length = 0
    previous = 0
    cycle_start = 0
    cycle = 0
    for position, (number, _) in enumerate(numbers):
        if number == 1:
            cycle_length = 1
            cycle_start = position
            cycle += 1
            if cycle >= 2 and cycle not in cycles_allowed:
                err(f'cycle {cycle} (column {passes[position]}) was not opened by Thomas: '
                    f'only he opens a cycle, with the label review-cycle-{cycle} on the PR')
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
    if head_sha != last_sha:
        err(f'the last pass read {last_sha}, but the PR head is {head_sha[:12]}: '
            'run a new pass on the head commit')
    # Two clean passes in a row on the head: the pass before the last one
    # belongs to the same cycle and read the head too.
    if len(numbers) < 2:
        err('only one pass: the PR needs two clean passes in a row on its head')
    else:
        (before, before_sha), (last, _) = numbers[-2], numbers[-1]
        if last != before + 1:
            err(f'the last two passes (P{before}, P{last}) are not two passes in a row '
                'of one cycle: the PR needs two clean passes in a row on its head')
        if head_sha != before_sha:
            err(f'the pass before the last read {before_sha}, but the PR head is '
                f'{head_sha[:12]}: the PR needs two clean passes in a row on its head')

    seen: dict[tuple[str, str], list[str]] = {}
    for row in rows:
        if not row or not row[0]:
            # Even empty, it is one more row of the table on GitHub.
            err('a row without a reviewer name: the table holds only the eight reviewer rows')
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

    # Claude and Codex both review (Thomas, 8 December: "8 sur 8").
    for engine in ENGINES:
        for profile in PROFILES:
            if (profile, engine) not in seen:
                err(f'missing row: {PROFILE_LABELS[profile]} ({engine.capitalize()})')
    if report.errors:
        return report

    # "-": Codex not run on that pass ("Codex non lancé"), allowed only before
    # the last two passes. A pass is atomic: the four Codex rows of a column
    # are all filled or all "-". The four Claude rows are always filled.
    for index, title in enumerate(passes):
        codex = [seen[(profile, 'codex')][index] in NOT_RUN
                 for profile in PROFILES if (profile, 'codex') in seen]
        if codex and any(codex) and not all(codex):
            err(f'{title}: the Codex rows must all be filled or all be "-"')

    for (profile, engine), cells in seen.items():
        label = f'{PROFILE_LABELS[profile]} ({engine.capitalize()})'
        for index, cell in enumerate(cells):
            title = passes[index]
            last_two = index >= len(cells) - 2
            if cell in NOT_RUN and engine == 'codex':
                if last_two:
                    err(f'{label}, {title}: Codex did not run; the last two passes '
                        'need the eight verdicts (four Claude, four Codex)')
                continue
            match = CELL.match(cell)
            if not match:
                expected = 'X,Y,Z or "-" when Codex did not run' if engine == 'codex' else 'X,Y,Z'
                err(f'{label}, {title}: "{cell}" must read {expected}')
                continue
            blocking, important = int(match.group(1)), int(match.group(2))
            if not (blocking or important):
                continue
            if last_two:
                err(f'{label}, {title}: {blocking} Bloquant(s) and {important} '
                    'Important(s) on one of the last two passes, which must both be clean')
            elif index >= cycle_start and head_sha == numbers[index][1]:
                err(f'{label}, {title}: {blocking} Bloquant(s) and {important} '
                    'Important(s) on the head commit in this cycle: fix them in a new '
                    'commit (or a human opens a new cycle), do not run the reviewers again')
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
    parser.add_argument('--cycle-events-file', help='JSON list of the PR issue events')
    parser.add_argument('--owner', default='', help='login allowed to open a cycle')
    args = parser.parse_args(argv)
    cycles_allowed: set[int] = set()
    if args.cycle_events_file:
        with open(args.cycle_events_file, encoding='utf-8') as handle:
            events = json.load(handle)
        if not isinstance(events, list):
            print('::error title=Review table::the cycle events file is not a JSON list')
            return 1
        cycles_allowed = authorized_cycles(events, args.owner)
    if args.body_file:
        with open(args.body_file, encoding='utf-8') as handle:
            body = handle.read()
    else:
        body = os.environ.get(args.body_env, '')
    report = check(body, args.head_sha, cycles_allowed)
    if report.ok:
        print('Review table OK: two passes in a row on the PR head, eight '
              'verdicts each, with no Bloquant and no Important.')
        return 0
    for error in report.errors:
        print(f'::error title=Review table::{escape_command_data(error)}')
    return 1


if __name__ == '__main__':
    sys.exit(main())
