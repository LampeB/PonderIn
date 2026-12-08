"""Check the review-loop report table in a pull request description.

Every pull request to main carries one table of the independent agent review
(docs/pr-validation.md, "Tableau de revue"):

    | Relecteur | P1 (abc1234) | P2 (def5678) | P3 (def5678) |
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
pass named after the commit it read, and a cell X,Y,Z per report:
Bloquants, Importants, other comments. The PR can merge only after two clean
passes in a row on its head (Thomas's rule of 8 December): the last two
columns are consecutive passes of one cycle, both read the PR head, both hold
the eight verdicts (four Claude, four Codex) and neither holds a Bloquant or
an Important. No pass of the current cycle on the head holds one either: a
finding on the final commit is fixed by a new commit, or a human opens a new
cycle; running the reviewers again until two passes come back clean is not
allowed.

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


def visible_lines(body: str, keep_indented: bool = False) -> list[str]:
    """Lines GitHub renders as text: no fenced or indented code, no HTML comment.

    With keep_indented (used to look for HTML), lines indented by four spaces
    or a tab are kept, since they are code only after a blank line, and
    comments closed on the line are kept too: only a line that is one whole
    comment is blanked, as an inline comment may be invalid and render.

    Code blocks are found first, because "<!--" inside code is plain text.
    A blanked line keeps its place so that line numbers stay comparable.
    """
    body = unicodedata.normalize('NFC', body).replace('\r\n', '\n')
    lines = []
    fence = None
    in_comment = False
    for line in body.split('\n'):
        stripped = line.lstrip()
        indent = len(line) - len(stripped)
        if fence:
            closing = re.fullmatch(r'(`{3,}|~{3,})\s*', stripped)
            if closing and closing.group(1)[0] == fence[0] and len(closing.group(1)) >= len(fence) and indent < 4:
                fence = None
            lines.append('')
            continue
        if not in_comment:
            opening = re.match(r'(`{3,}|~{3,})(.*)$', stripped)
            # A backtick fence's info string holds no backtick (CommonMark).
            if opening and indent < 4 and not (opening.group(1)[0] == '`' and '`' in opening.group(2)):
                fence = opening.group(1)
                lines.append('')
                continue
            if not keep_indented and (line.startswith('    ') or line.startswith('\t')):
                lines.append('')
                continue
        # An HTML comment that spans lines starts only at the start of a line
        # (GitHub's HTML block); elsewhere only a comment closed on the same
        # line is hidden. Inline code spans are kept as they are.
        if not in_comment and re.match(r' {0,3}<!--', line) and '-->' not in line:
            in_comment = True
            lines.append('')
            continue
        if in_comment:
            end = line.find('-->')
            if end < 0:
                lines.append('')
                continue
            in_comment = False
            line = line[end + 3:]
        if keep_indented:
            lines.append('' if WHOLE_LINE_COMMENT.fullmatch(line) else line)
        else:
            lines.append(strip_inline_comments(line))
    return lines


def strip_inline_comments(line: str) -> str:
    """Remove <!-- ... --> closed on this line, outside inline code spans."""
    parts = re.split(r'(`+[^`]*?`+)', line)
    return ''.join(part if part.startswith('`') else re.sub(r'<!--.*?-->', '', part)
                   for part in parts)


# Any raw HTML can hide or fold what follows it (<details>, <div>, <script>,
# <pre>, a tag split over two lines, an unknown tag...), so the review table
# must come before the first HTML tag of the description, and the check fails
# closed: anything that may start a tag counts ("<" then a letter, "/", "?"
# or "!"), even escaped, in inline code or in an indented line. Only a
# comment alone on its line (or spanning lines) and an autolink
# (<https://...>, <a@b.c>) are allowed (docs/pr-validation.md, "Tableau de
# revue"): put the review table first.
HTML_START = re.compile(r'<(?:[A-Za-z][A-Za-z0-9-]*(?=[\s/>]|$)|/[A-Za-z]|[?!])')
WHOLE_LINE_COMMENT = re.compile(r' {0,3}<!--(?!-?>)(?:(?!--).)*-->\s*')
HIDDEN_TABLE_HINT = ('a "Relecteur" table was found after an HTML tag, which can hide it: '
                     'put the review table before any "<" followed by a letter, "/", "?" '
                     'or "!" (even escaped or in backticks), for example at the top of '
                     'the description')
SEVERAL_TABLES_HINT = ('several lines hold "Relecteur" and "|" (a second table, quoted, in '
                       'a list, indented, with HTML or after HTML): keep exactly one review '
                       'table, at the top level')


def is_review_header(line: str) -> bool:
    cells = split_row(line)
    return bool(cells) and cells[0].casefold() == 'relecteur'


def find_tables(body: str, notes: list[str]) -> list[list[list[str]]]:
    """Return every top-level Markdown table whose first header cell is "Relecteur".

    The source lines are read as written, inline comments and code included.
    Top level means every line of the table starts with "|" in column 0 (not
    indented under a list item, not quoted, nothing glued before the "|"),
    with a blank line before and after it, and nothing that may start an HTML
    tag comes before it or inside it. `notes` receives the reasons to refuse
    the description: a table that was not read, a second "Relecteur" line in
    any form, HTML in the table, or a line glued to it.
    """
    tables = []
    lines = visible_lines(body, keep_indented=True)
    # Fail closed on a second table: any other line naming "Relecteur" next
    # to a "|", whatever its markup (quote, list, <strong>, no leading "|").
    if sum(1 for line in lines if '|' in line and 'relecteur' in line.casefold()) > 1:
        notes.append(SEVERAL_TABLES_HINT)
    seen_html = False
    i = 0
    while i < len(lines):
        line = lines[i]
        if seen_html and line.startswith('|') and is_review_header(line):
            notes.append(HIDDEN_TABLE_HINT)
        if not seen_html and line.startswith('|') and i + 1 < len(lines):
            header = split_row(line)
            separator = lines[i + 1].strip() if lines[i + 1].startswith('|') else ''
            if (is_review_header(line)
                    and re.fullmatch(r'\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)*\|?', separator)
                    and len(split_row(separator)) == len(header)):
                # Glued to a quote, list item or paragraph, the table is read
                # by GitHub as the end of that paragraph, not as a table.
                if i > 0 and lines[i - 1].strip():
                    notes.append('the review table must follow a blank line: glued to '
                                 'the line before it, GitHub does not show it as a table')
                rows = [header]
                start = i
                i += 2
                while i < len(lines) and lines[i].startswith('|'):
                    rows.append(split_row(lines[i]))
                    i += 1
                if any(HTML_START.search(lines[k]) for k in range(start, i)):
                    notes.append('the review table holds HTML or a comment: write it in '
                                 'plain Markdown')
                # GitHub keeps reading table rows until a blank line, even
                # without any "|": such a row would be shown, not checked.
                if i < len(lines) and lines[i].strip():
                    notes.append(f'line "{lines[i].strip()[:60]}" is glued to the review '
                                 'table and shows as a row on GitHub: leave a blank line '
                                 'after the table')
                tables.append(rows)
                continue
        if HTML_START.search(line):
            seen_html = True
        i += 1
    return tables


def normalise_name(name: str) -> str:
    return re.sub(r'\s*/\s*', '/', re.sub(r'\s+', ' ', name.strip())).casefold()


def classify(label: str) -> tuple[str | None, str | None]:
    match = ENGINE_IN_LABEL.search(label)
    engine = match.group(1).strip().casefold() if match else None
    name = normalise_name(label[:match.start()] if match else label)
    profile = next((key for key, names in PROFILES.items()
                    if name in {normalise_name(n) for n in names}), None)
    return profile, engine if engine in ENGINES else None


def check(body: str, head_sha: str) -> Report:
    report = Report()
    err = report.errors.append
    head_sha = head_sha.strip().lower()
    if not re.fullmatch(r'[0-9a-f]{40}', head_sha):
        err(f'head SHA is not a full commit id: {head_sha!r}')
        return report

    notes: list[str] = []
    tables = find_tables(body or '', notes)
    if not tables:
        if HIDDEN_TABLE_HINT in notes:
            err(f'no review table: {HIDDEN_TABLE_HINT}')
        else:
            err('no review table: add a table whose first column is "Relecteur", '
                'at the top level of the description with every line starting '
                'with "|", before any HTML tag (not in a list, quote or code block; '
                'see docs/pr-validation.md, "Tableau de revue")')
        return report
    # A second "Relecteur" table, even hidden, or a row GitHub shows but the
    # script cannot read: refuse rather than guess which one Thomas sees.
    for note in dict.fromkeys(notes):
        err(note)
    if report.errors:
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
    cycle_start = 0
    for position, (number, _) in enumerate(numbers):
        if number == 1:
            cycle_length = 1
            cycle_start = position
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
    # Two clean passes in a row on the head: the pass before the last one
    # belongs to the same cycle and read the head too.
    if len(numbers) < 2:
        err('only one pass: the PR needs two clean passes in a row on its head')
    else:
        (before, before_sha), (last, _) = numbers[-2], numbers[-1]
        if last != before + 1:
            err(f'the last two passes (P{before}, P{last}) are not two passes in a row '
                'of one cycle: the PR needs two clean passes in a row on its head')
        if not head_sha.startswith(before_sha):
            err(f'the pass before the last read {before_sha}, but the PR head is '
                f'{head_sha[:12]}: the PR needs two clean passes in a row on its head')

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
            elif index >= cycle_start and head_sha.startswith(numbers[index][1]):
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
    args = parser.parse_args(argv)
    if args.body_file:
        with open(args.body_file, encoding='utf-8') as handle:
            body = handle.read()
    else:
        body = os.environ.get(args.body_env, '')
    report = check(body, args.head_sha)
    if report.ok:
        print('Review table OK: two passes in a row on the PR head, eight '
              'verdicts each, with no Bloquant and no Important.')
        return 0
    for error in report.errors:
        print(f'::error title=Review table::{escape_command_data(error)}')
    return 1


if __name__ == '__main__':
    sys.exit(main())
