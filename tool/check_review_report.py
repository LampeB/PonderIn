"""Check the review-loop report table in a pull request description.

Every pull request to main opens its description with one table of the
independent agent review (docs/pr-validation.md, "Review table"); only
blank lines and comments alone on their line may come before it:

    | Reviewer | P1 (<40-char id>) | P2 (<40-char id>) | P3 (<same id>) |
    |---|---|---|---|
    | Product/contract (Claude) | 1,2,0 | 0,0,1 | 0,0,0 |
    | Code quality (Claude) | 0,0,0 | 0,0,0 | 0,0,2 |
    | Correctness/tests (Claude) | 0,1,0 | 0,0,0 | 0,0,0 |
    | Security/delivery (Claude) | 0,0,0 | 0,0,0 | 0,0,0 |
    | AI instructions/configuration (Claude) | 0,0,0 | 0,0,0 | 0,0,0 |
    | Product/contract (Codex) | 0,1,0 | 0,0,0 | 0,0,0 |
    | Code quality (Codex) | 0,0,0 | 0,0,0 | 0,0,0 |
    | Correctness/tests (Codex) | 0,0,0 | 0,0,0 | 0,0,0 |
    | Security/delivery (Codex) | 0,0,0 | 0,0,0 | 0,0,0 |
    | AI instructions/configuration (Codex) | 0,0,0 | 0,0,0 | 0,0,0 |

One row per reviewer profile and engine (Claude and Codex), one column per
pass named after the full id of the commit it read (40 hex characters,
compared exactly), and a cell X,Y,Z per report: Blockers, Important
findings, other comments. The PR can merge only after two clean passes in a
row on its head (Thomas's rule of 8 December): the last two columns are
consecutive passes of one cycle, both read the PR head, both hold the
verdicts of every required reviewer, and neither holds a Blocker or an
Important finding. No earlier pass on the head holds one either: a finding
on the final commit is fixed by a new commit; running the reviewers again
until two passes come back clean is not allowed. A PR has one cycle, P1 to
P10 at most: a second P1 is refused (Thomas, 9 December 2026). After ten
passes without two clean ones in a row, the PR is closed and Thomas decides.

A reviewer is a profile on one engine. The required ones follow the files
the PR changes (Thomas, 9 December 2026: no code reviewer when there is no
code to review), its size and the sensitive zones it touches (Thomas,
12 December 2026): both engines for each profile, except on very small PRs
outside the sensitive zones, where one engine can be enough. Each pass of
the table that holds a Blocker raises the PR to the next level that adds a
reviewer, up to the four general profiles on both engines. A PR that changes
what AI agents are told or allowed to do (the [ai] table of the matrix) also
needs the fifth profile, AI instructions/configuration, on both engines at
every level. See review_steps() and tool/review-matrix.toml.
Without the list of files, all ten reviewers; without the size, the PR
counts as large.

Usage:
  check_review_report.py --head-sha <sha> (--body-file <path> | --body-env <name>)
                         [--changed-files <path>] [--lines <n>]
  check_review_report.py --required-for <path> [--lines <n>]
                         [--blocker-passes <n>] [--short]
--changed-files (or the REVIEW_CHANGED_FILES environment variable) names a
file listing the paths the PR changes, one per line, renamed files under
both names; missing or empty, all ten reviewers are required.
--lines gives the size of the PR, lines added plus lines deleted; without
it, in GitHub Actions, the size is read from the pull_request event
(GITHUB_EVENT_PATH). Missing, 0 or not a whole number, the PR counts as large.
The level of the PR (N0 to N5) and its reason go to stderr.
--required-for prints the required rows for such a list and exits 0; with
--short, the comma-separated short names of the Codex profiles, which the
Codex launcher takes (pc,cq,ct,sd,ai), or nothing when Codex is not required.
--blocker-passes gives the number of passes so far that hold a Blocker (the
check itself counts them in the table).
The reviewers each path needs come from tool/review-matrix.toml, read next to
this script; if it is missing or invalid, a warning goes to stderr and all
ten reviewers are required.
A cell "n/a" marks a reviewer not yet required at that pass (a later commit or
a Blocker added it); it is refused in the last two passes.
Exits 0 when the table allows the merge, 1 otherwise, with one line per error.
"""

from __future__ import annotations

import argparse
import itertools
import json
import os
import re
import sys
import unicodedata
from dataclasses import dataclass, field
from pathlib import Path

# Row label of each profile (compared without case, spaces around "/" or
# the engine in parentheses). English only: a PR is checked by the script of
# main, so the French labels of before batch 6b were read only there.
PROFILES = {
    'product': ('Product/contract',),
    'quality': ('Code quality',),
    'correctness': ('Correctness/tests',),
    'security': ('Security/delivery',),
    'ai': ('AI instructions/configuration',),
}
PROFILE_LABELS = {key: names[0] for key, names in PROFILES.items()}
ENGINES = ('claude', 'codex')
MAX_PASSES = 10

# Which reviewers a changed path needs (Thomas, 9 December 2026: the reviewers
# follow what the PR does). The rule lives in tool/review-matrix.toml, next to
# this script, so in CI it is the matrix of main. Missing or invalid, every
# path needs all ten reviewers (fail closed).
Reviewer = tuple[str, str]  # (profile, engine)
ALL_REVIEWERS: frozenset[Reviewer] = frozenset(itertools.product(PROFILES, ENGINES))
# AI instructions/configuration is not a profile of a kind of file: it is added
# to any PR that changes a path of the matrix's [ai] table, on both engines at
# every level (Thomas, plan of 12 December 2026). The matrix cannot name it.
AI_REVIEWERS: frozenset[Reviewer] = frozenset(('ai', engine) for engine in ENGINES)
GENERAL_PROFILES = tuple(p for p in PROFILES if p != 'ai')
MATRIX_PATH = Path(__file__).resolve().with_name('review-matrix.toml')
MATRIX_VERSION = 4
# The level of a PR, from its size and the sensitive zones it touches. From
# one level to the next, no kind of file loses a reviewer (parse_matrix).
MATRIX_LEVELS = ('N0', 'N1', 'N2', 'N3', 'N4')
# Above them, reached only by escalation: the four general profiles on both
# engines, set here so that no matrix can weaken it.
TOP_LEVEL = 'N5'
TOP_REVIEWERS = ALL_REVIEWERS - AI_REVIEWERS
# The only level where a kind can run on one engine (very small PRs outside
# the sensitive zones); the script refuses `engines` at any other one.
SINGLE_ENGINE_LEVEL = 'N0'
LEVELS = (*MATRIX_LEVELS, TOP_LEVEL)
LEVEL_BY_SIZE_AND_ZONE = {  # (size, sensitive)
    ('very small', False): 'N0',
    ('small', False): 'N1',
    ('large', False): 'N2',
    ('very small', True): 'N3',
    ('small', True): 'N3',
    ('large', True): 'N4',
}
# .codex/ (Codex's project configuration and the reviewer profiles): any PR
# that changes it needs Security/delivery and AI instructions/configuration on
# both engines, whatever the matrix gives (Thomas, 12 December 2026, with the
# Codex review of such PRs).
CODEX_PATHS = ('.codex',)
CODEX_REVIEWERS = AI_REVIEWERS | {('security', engine) for engine in ENGINES}


class MatrixError(ValueError):
    """The review matrix is missing or does not follow its format."""


@dataclass(frozen=True)
class Kind:
    name: str
    prefixes: tuple[str, ...]
    suffixes: tuple[str, ...]
    reviewers: dict[str, frozenset[Reviewer]]  # by level

    def matches(self, folded: str) -> bool:
        return folded.startswith(self.prefixes) or folded.endswith(self.suffixes)


@dataclass(frozen=True)
class Matrix:
    kinds: tuple[Kind, ...]  # first match wins
    default: dict[str, frozenset[Reviewer]]  # a path that matches no kind, by level
    very_small_up_to: int  # changed lines
    small_up_to: int
    sensitive: tuple[str, ...]  # prefixes
    ai_folders: tuple[str, ...]  # each ends with "/"
    ai_files: tuple[str, ...]  # whole paths
    ai_file_names: tuple[str, ...]  # in any folder

    def is_ai(self, folded: str) -> bool:
        """Whether this path says what AI agents do or may do."""
        folded = folded.rstrip('. ')  # Windows opens "AGENTS.md." as AGENTS.md
        return (f'{folded}/'.startswith(self.ai_folders) or folded in self.ai_files
                or folded.rsplit('/', 1)[-1] in self.ai_file_names)

    def is_sensitive(self, folded: str) -> bool:
        return folded.startswith(self.sensitive) or self.is_ai(folded)

    def reviewers_for(self, folded: str, level: str) -> frozenset[Reviewer]:
        kind = next((k for k in self.kinds if k.matches(folded)), None)
        return (kind.reviewers if kind else self.default)[level]

    def size_of(self, lines: int | None) -> str:
        """The size class; unknown, or 0 (only binary or renamed files), is large."""
        if not lines or lines > self.small_up_to:
            return 'large'
        return 'very small' if lines <= self.very_small_up_to else 'small'


def _table(value, where: str, keys: set[str], required: set[str]) -> dict:
    if not isinstance(value, dict):
        raise MatrixError(f'{where} must be a table')
    unknown, missing = set(value) - keys, required - set(value)
    if unknown:
        raise MatrixError(f'{where}: unknown key(s) {", ".join(sorted(unknown))}')
    if missing:
        raise MatrixError(f'{where}: missing key(s) {", ".join(sorted(missing))}')
    return value


def _strings(value, where: str) -> tuple[str, ...]:
    if not isinstance(value, list) or not all(isinstance(v, str) and v.strip() for v in value):
        raise MatrixError(f'{where} must be a list of non-empty strings')
    found = tuple(v.strip().replace('\\', '/').lstrip('/').casefold() for v in value)
    if not all(found):  # an empty prefix or suffix would match every path
        raise MatrixError(f'{where} must not hold "/" alone')
    return found


def _names(value, where: str, what: str, known) -> frozenset[str]:
    if not isinstance(value, list) or not all(isinstance(v, str) for v in value):
        raise MatrixError(f'{where} must be a list of strings')
    if not value:
        raise MatrixError(f'{where} must name at least one {what}')
    unknown = set(value) - set(known)  # exact names: no case or space folding
    if unknown:
        raise MatrixError(f'{where}: unknown {what}(s) {", ".join(sorted(unknown))}')
    return frozenset(value)


def _reviewers_by_level(raw: dict, where: str) -> dict[str, frozenset[Reviewer]]:
    """The `profiles` of a kind and its `engines`, which only N0 can restrict."""
    levels = set(MATRIX_LEVELS)
    profiles = _table(raw['profiles'], f'{where}, profiles', levels, levels)
    engines = _table(raw.get('engines', {}), f'{where}, engines', {SINGLE_ENGINE_LEVEL}, set())
    found = {}
    for level in MATRIX_LEVELS:
        found[level] = frozenset(itertools.product(
            _names(profiles[level], f'{where}, profiles, {level}', 'profile', GENERAL_PROFILES),
            _names(engines.get(level, list(ENGINES)), f'{where}, engines, {level}', 'engine', ENGINES)))
    for lower, higher in itertools.pairwise(MATRIX_LEVELS):
        lost = found[lower] - found[higher]
        if lost:
            raise MatrixError(f'{where}: {higher} loses {", ".join(row_labels(lost))} of {lower}')
    return found


def _name(value, where: str) -> str:
    if not isinstance(value, str) or not value.strip():
        raise MatrixError(f'{where}: name must be a non-empty string')
    return value


def parse_matrix(data: dict) -> Matrix:
    """Check the parsed TOML of the matrix; any doubt raises MatrixError."""
    keys = {'version', 'size', 'sensitive', 'ai', 'kind', 'default'}
    data = _table(data, 'matrix', keys, keys)
    if type(data['version']) is not int or data['version'] != MATRIX_VERSION:
        raise MatrixError(f'version must be {MATRIX_VERSION}')
    limits = {'very_small_up_to', 'small_up_to'}
    size = _table(data['size'], 'size', limits, limits)
    very_small, small = size['very_small_up_to'], size['small_up_to']
    if type(very_small) is not int or type(small) is not int or not 0 < very_small < small:
        raise MatrixError('size: very_small_up_to and small_up_to must be whole numbers above 0, '
                          'the first one lower')
    sensitive = _strings(_table(data['sensitive'], 'sensitive', {'prefixes'}, {'prefixes'})['prefixes'],
                         'sensitive, prefixes')
    if not sensitive:
        raise MatrixError('sensitive, prefixes must name at least one prefix')
    ai_keys = {'folders', 'files', 'file_names'}
    ai = {key: _strings(value, f'ai, {key}')
          for key, value in _table(data['ai'], 'ai', ai_keys, ai_keys).items()}
    if not all(ai.values()):
        raise MatrixError('ai: folders, files and file_names must each name at least one entry')
    if not all(folder.endswith('/') for folder in ai['folders']):
        raise MatrixError('ai, folders must each end with "/"')
    if any('/' in name for name in ai['file_names']):
        raise MatrixError('ai, file_names must hold file names, without a folder')
    if not isinstance(data['kind'], list) or not data['kind']:
        raise MatrixError('kind must be a non-empty list of [[kind]] tables')
    kinds, names = [], set()
    for index, raw in enumerate(data['kind'], 1):
        where = f'kind {index}'
        raw = _table(raw, where, {'name', 'prefixes', 'suffixes', 'profiles', 'engines'},
                     {'name', 'profiles'})
        name = _name(raw['name'], where)
        if name in names:
            raise MatrixError(f'{where}: name must be unique')
        names.add(name)
        prefixes = _strings(raw.get('prefixes', []), f'{where}, prefixes')
        suffixes = _strings(raw.get('suffixes', []), f'{where}, suffixes')
        if not (prefixes or suffixes):
            raise MatrixError(f'{where}: needs prefixes or suffixes')
        kinds.append(Kind(name, prefixes, suffixes, _reviewers_by_level(raw, where)))
    default = _table(data['default'], 'default', {'name', 'profiles', 'engines'}, {'name', 'profiles'})
    _name(default['name'], 'default')
    return Matrix(tuple(kinds), _reviewers_by_level(default, 'default'), very_small, small, sensitive,
                  ai['folders'], ai['files'], ai['file_names'])


def load_matrix(path: str | os.PathLike = MATRIX_PATH) -> Matrix:
    try:
        import tomllib  # Python 3.11 or later
        with open(path, 'rb') as handle:
            data = tomllib.load(handle)
    except (ImportError, OSError, ValueError) as error:  # TOMLDecodeError is a ValueError
        raise MatrixError(f'cannot read {path}: {error}') from error
    return parse_matrix(data)


_matrix_cache: dict[str, tuple[Matrix | None, str | None]] = {}


def matrix_state() -> tuple[Matrix | None, str | None]:
    """The matrix next to this script and None, or None and why it is unusable."""
    key = str(MATRIX_PATH)
    if key not in _matrix_cache:
        try:
            _matrix_cache[key] = (load_matrix(MATRIX_PATH), None)
        except MatrixError as error:
            _matrix_cache[key] = (None, str(error))
    return _matrix_cache[key]


def default_matrix() -> Matrix | None:
    """The matrix next to this script, or None (all ten reviewers) if invalid."""
    return matrix_state()[0]


def matrix_problem() -> str | None:
    """Why the matrix cannot be used, or None when it is valid."""
    return matrix_state()[1]


_USE_DEFAULT = object()


# Other names under which Windows opens the folders of AI instructions: trailing
# dots or spaces, or the 8.3 short name (CODEX_NAME in codex-review.sh).
AI_FOLDER_ALIAS = re.compile(r'(?:\.(codex|claude|agents)[. ]*|(codex|claude|agents)~[0-9]+)(?=/|$)')


def fold_path(path: str) -> str:
    """The form the matrix compares: lower case, "/" only, none in front, and
    the usual name of an AI instructions folder written another way."""
    folded = path.strip().replace('\\', '/').lstrip('/').casefold()
    alias = AI_FOLDER_ALIAS.match(folded)
    return f'.{alias[1] or alias[2]}{folded[alias.end():]}' if alias else folded


def named_paths(paths: list[str] | None) -> list[str]:
    return [p for p in (paths or []) if p.strip()]


def row_labels(reviewers) -> list[str]:
    """The table rows of these reviewers, Claude first, in the usual order."""
    return [f'{PROFILE_LABELS[profile]} ({engine.capitalize()})'
            for engine in ENGINES for profile in PROFILES if (profile, engine) in reviewers]


def review_level(paths: list[str], lines: int | None, matrix: Matrix) -> tuple[str, str]:
    """The level of the whole PR before any Blocker, and why."""
    size = matrix.size_of(lines)
    zone = next((p for p in paths if matrix.is_sensitive(fold_path(p))), None)
    reason = f'{size}, {lines} changed lines' if lines else (
        'unknown size, counted as large' if lines is None else
        '0 changed lines (binary or renamed files only), counted as large')
    reason += f'; sensitive zone: {zone.strip()}' if zone else '; no sensitive zone'
    return LEVEL_BY_SIZE_AND_ZONE[size, zone is not None], reason


def reviewers_for_path(path: str, level: str, matrix=_USE_DEFAULT) -> frozenset[Reviewer]:
    """The reviewers one path needs in a PR of this level."""
    if matrix is _USE_DEFAULT:
        matrix = default_matrix()
    if matrix is None:
        return ALL_REVIEWERS
    folded = fold_path(path)
    needed = TOP_REVIEWERS if level == TOP_LEVEL else matrix.reviewers_for(folded, level)
    if folded.split('/', 1)[0] in CODEX_PATHS:
        needed |= CODEX_REVIEWERS
    if matrix.is_ai(folded):
        needed |= AI_REVIEWERS
    return needed


Step = tuple[str, frozenset[Reviewer]]  # a level and the reviewers it requires
FULL_REVIEW: tuple[Step, ...] = ((TOP_LEVEL, ALL_REVIEWERS),)


def review_steps(paths: list[str] | None, lines: int | None = None,
                 matrix=_USE_DEFAULT) -> tuple[Step, ...]:
    """The level of the PR, then each higher level that adds a reviewer.

    Each pass with a Blocker moves the PR one step up (step_after). No list
    of files, or no matrix: every reviewer from the start.
    """
    if matrix is _USE_DEFAULT:
        matrix = default_matrix()
    paths = named_paths(paths)
    if not paths or matrix is None:
        return FULL_REVIEW
    level, _ = review_level(paths, lines, matrix)
    steps: list[Step] = []
    for step in LEVELS[LEVELS.index(level):]:
        needed = frozenset().union(*(reviewers_for_path(p, step, matrix) for p in paths))
        if not steps or needed != steps[-1][1]:
            steps.append((step, needed))
    return tuple(steps)


def step_after(steps: tuple[Step, ...], blocker_passes: int) -> Step:
    """The step of the PR after this number of passes that hold a Blocker."""
    return steps[min(blocker_passes, len(steps) - 1)]


def describe_level(paths: list[str] | None, lines: int | None) -> str:
    """One line for the log: the level of the PR before any Blocker, and why."""
    matrix, paths = default_matrix(), named_paths(paths)
    if matrix is None:
        return 'Review level: the review matrix is unusable: all five profiles, on Claude and Codex'
    if not paths:
        return 'Review level: no list of changed files: all five profiles, on Claude and Codex'
    level, reason = review_level(paths, lines, matrix)
    return f'Review level {level} ({reason})'


def describe_escalation(level: str, blocker_passes: int) -> str:
    return f'level {level} after {blocker_passes} pass(es) with a Blocker'


def read_lines(text: str | None) -> int | None:
    """The number of changed lines, or None (counted as large) if unusable."""
    text = (text or '').strip()
    return int(text) if re.fullmatch(r'[0-9]{1,9}', text) else None


def event_lines(source: str | None) -> int | None:
    """Lines added plus deleted, from a GitHub pull_request event file.

    None (counted as large) without a file or without both counts.
    """
    if not source:
        return None
    try:
        with open(source, encoding='utf-8') as handle:
            pull = json.load(handle)['pull_request']
            counts = [pull['additions'], pull['deletions']]
    except (OSError, ValueError, KeyError, TypeError):
        return None
    return sum(counts) if all(type(n) is int and n >= 0 for n in counts) else None


def read_paths(source: str | None) -> list[str] | None:
    if not source:
        return None
    try:
        with open(source, encoding='utf-8') as handle:
            return handle.read().splitlines()
    except (OSError, UnicodeDecodeError):
        return None  # no readable list: all ten reviewers (fail closed)


# The full commit id, compared exactly: a prefix could name another commit.
PASS_HEADER = re.compile(r'^P([1-9][0-9]*)\s*\(\s*`?([0-9a-f]{40})`?\s*\)$', re.IGNORECASE)
CELL = re.compile(r'^([0-9]+)\s*,\s*([0-9]+)\s*,\s*([0-9]+)$')
NOT_RUN = {'-', '—', '–'}
# A reviewer not yet required at that pass (a later commit or a Blocker added
# it): allowed in any row, before the last two passes only.
NOT_REQUIRED = {'n/a'}
SHORT_NAMES = {'product': 'pc', 'quality': 'cq', 'correctness': 'ct', 'security': 'sd', 'ai': 'ai'}
ENGINE_IN_LABEL = re.compile(r'\(([^()]*)\)\s*$')


@dataclass
class Report:
    errors: list[str] = field(default_factory=list)
    level: str = ''  # the level the table was checked at, once its rows are read
    reviewers: frozenset[Reviewer] = frozenset()  # the ones required at that level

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
# it: the check fails closed (docs/pr-validation.md, "Review table").
WHOLE_LINE_COMMENT = re.compile(r' {0,3}<!--(?!-?>)(?:(?!--).)*-->[ \t]*')
HTML_START = re.compile(r'<(?:[A-Za-z][A-Za-z0-9-]*(?=[\s/>]|$)|/[A-Za-z]|[?!])')
SEPARATOR = re.compile(r'\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)*\|?')
NOT_FIRST_HINT = ('the review table must open the description: only blank lines and '
                  'comments alone on their line (<!-- ... -->) may come before it, with '
                  'every line of the table starting with "|" (see docs/pr-validation.md, '
                  '"Review table")')
SEVERAL_TABLES_HINT = ('another line holds "Reviewer" and "|" (a second table, an example '
                       'in code, a quote...): keep exactly one review table, and no other '
                       'line naming "Reviewer" next to a "|"')


def is_blank(line: str) -> bool:
    """Blank as CommonMark says: spaces and tabs only (not a no-break space)."""
    return line.strip(' \t') == ''


def is_review_header(line: str) -> bool:
    cells = split_row(line)
    return bool(cells) and cells[0].casefold() == 'reviewer'


def find_table(body: str, errors: list[str]) -> list[list[str]] | None:
    """Return the review table that opens the description, rows of cells.

    The source is read as written: no Markdown is interpreted. The table is
    the first line that is neither blank nor a comment alone on its line; it
    starts with "| Reviewer", every line starts with "|" in column 0, it
    holds no HTML or comment, and a blank line (or the end) follows it.
    Any other line holding "Reviewer" and "|" refuses the description.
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
    if any('|' in line and 'reviewer' in line.casefold()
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


def blocker_passes(rows, passes: int) -> int:
    """The number of passes that hold a Blocker, the last one left out.

    A Blocker raises the passes after it: one on the last pass has none to
    raise yet, and check() refuses the merge for it anyway.
    """
    matches = [[CELL.match(cells[index]) for cells in rows] for index in range(passes - 1)]
    return sum(any(m and int(m.group(1)) for m in column) for column in matches)


def check(body: str, head_sha: str, steps: tuple[Step, ...] = FULL_REVIEW) -> Report:
    """Check the table of a PR whose review follows these steps (review_steps)."""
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

    # One cycle per PR: P1, P2, ... P10 at most, in order. A second P1 would
    # restart the count, so it is refused: sessions act on GitHub with
    # Thomas's account, so nothing in the PR can prove he opened a cycle.
    for position, (number, _) in enumerate(numbers):
        if number != position + 1:
            if number == 1:
                err(f'a second P1 (column {position + 1}): a PR has one review cycle; after '
                    f'{MAX_PASSES} passes without two clean ones in a row, close the '
                    'PR and Thomas decides')
            else:
                err(f'pass P{number} in column {position + 1}: number the passes P1, P2, P3, ...')
            break
    if len(numbers) > MAX_PASSES:
        err(f'more than {MAX_PASSES} passes: the loop stops, close the PR and '
            'Thomas decides')
    if report.errors:
        return report

    last_sha = numbers[-1][1]
    if head_sha != last_sha:
        err(f'the last pass read {last_sha}, but the PR head is {head_sha[:12]}: '
            'run a new pass on the head commit')
    # Two clean passes in a row on the head: the pass before the last one
    # read the head too.
    if len(numbers) < 2:
        err('only one pass: the PR needs two clean passes in a row on its head')
    else:
        before_sha = numbers[-2][1]
        if head_sha != before_sha:
            err(f'the pass before the last read {before_sha}, but the PR head is '
                f'{head_sha[:12]}: the PR needs two clean passes in a row on its head')

    seen: dict[tuple[str, str], list[str]] = {}
    for row in rows:
        if not row or not row[0]:
            # Even empty, it is one more row of the table on GitHub.
            err('a row without a reviewer name: the table holds only reviewer rows')
            continue
        profile, engine = classify(row[0])
        if profile is None or engine is None:
            err(f'row "{row[0]}" must name a profile and its engine, '
                'for example "Product/contract (Claude)"')
            continue
        if (profile, engine) in seen:
            err(f'row "{row[0]}" appears twice')
            continue
        cells = row[1:]
        if len(cells) != len(passes):
            err(f'row "{row[0]}" has {len(cells)} cells for {len(passes)} passes')
            continue
        seen[(profile, engine)] = cells

    # Every reviewer the changed files, the size and the zones require, plus
    # the ones added by each pass with a Blocker (Thomas, 12 December). Other
    # rows are optional, and checked the same way when present.
    raised = blocker_passes(seen.values(), len(passes))
    report.level, report.reviewers = step_after(steps, raised)
    missing = report.reviewers - set(seen)
    for label in row_labels(missing & steps[0][1]):
        err(f'missing row: {label}')
    for label in row_labels(missing - steps[0][1]):
        err(f'missing row: {label} ({describe_escalation(report.level, raised)})')
    if report.errors:
        return report

    # "-": Codex not run on that pass ("Codex not run"), allowed only before
    # the last two passes. A pass is atomic: the Codex rows of a column are
    # all filled or all "-" ("n/a" aside). The Claude rows are always filled.
    for index, title in enumerate(passes):
        codex = [seen[(profile, 'codex')][index] in NOT_RUN
                 for profile in PROFILES if (profile, 'codex') in seen
                 and seen[(profile, 'codex')][index].casefold() not in NOT_REQUIRED]
        if codex and any(codex) and not all(codex):
            err(f'{title}: the Codex rows must all be filled or all be "-"')

    for (profile, engine), cells in seen.items():
        label = f'{PROFILE_LABELS[profile]} ({engine.capitalize()})'
        for index, cell in enumerate(cells):
            title = passes[index]
            last_two = index >= len(cells) - 2
            if cell.casefold() in NOT_REQUIRED:
                if last_two:
                    err(f'{label}, {title}: "n/a" (reviewer not yet required) is allowed only '
                        'before the last two passes, which need every reviewer of the table')
                continue
            if cell in NOT_RUN and engine == 'codex':
                if last_two:
                    err(f'{label}, {title}: Codex did not run; the last two passes '
                        'need every reviewer of the table')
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
                err(f'{label}, {title}: {blocking} Blocker(s) and {important} '
                    'Important finding(s) on one of the last two passes, which must both be clean')
            elif head_sha == numbers[index][1]:
                err(f'{label}, {title}: {blocking} Blocker(s) and {important} '
                    'Important finding(s) on the head commit in an earlier pass: fix them in a new '
                    'commit, do not run the reviewers again')
    return report


def escape_command_data(text: str) -> str:
    """Escape text for a GitHub workflow command, as @actions/core does."""
    return text.replace('%', '%25').replace('\r', '%0D').replace('\n', '%0A')


def whole_number(text: str) -> int:
    if not re.fullmatch(r'[0-9]{1,2}', text):
        raise argparse.ArgumentTypeError(f'{text!r} is not a number of passes')
    return int(text)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--head-sha')
    source = parser.add_mutually_exclusive_group()
    source.add_argument('--body-file')
    source.add_argument('--body-env')
    parser.add_argument('--changed-files', default=os.environ.get('REVIEW_CHANGED_FILES') or None)
    parser.add_argument('--lines', help='lines added plus lines deleted in the PR '
                        '(by default, read from the GitHub event)')
    parser.add_argument('--required-for', metavar='PATH')
    parser.add_argument('--blocker-passes', type=whole_number, metavar='N',
                        help='with --required-for: the passes so far that hold a Blocker')
    parser.add_argument('--short', action='store_true',
                        help='with --required-for: print the short names of the Codex profiles, '
                        'for tool/codex-review.sh')
    args = parser.parse_args(argv)
    if args.blocker_passes is not None and not args.required_for:
        parser.error('--blocker-passes goes with --required-for: the check counts them in the table')
    problem = matrix_problem()
    if problem:
        print(f'::warning title=Review matrix::{escape_command_data(problem)}: '
              'all five profiles are required, on Claude and Codex', file=sys.stderr)
    lines = (event_lines(os.environ.get('GITHUB_EVENT_PATH')) if args.lines is None
             else read_lines(args.lines))
    if args.required_for:
        paths = read_paths(args.required_for)
        print(describe_level(paths, lines), file=sys.stderr)
        raised = args.blocker_passes or 0
        level, needed = step_after(review_steps(paths, lines), raised)
        if raised:
            print(f'Raised by escalation: {describe_escalation(level, raised)}', file=sys.stderr)
        if args.short:
            codex = [SHORT_NAMES[p] for p in PROFILES if (p, 'codex') in needed]
            if codex:
                print(','.join(codex))
            else:
                print('Codex is not required: do not run tool/codex-review.sh', file=sys.stderr)
            return 0
        print('\n'.join(row_labels(needed)))
        return 0
    if not args.head_sha or not (args.body_file or args.body_env):
        parser.error('--head-sha and one of --body-file or --body-env are required')
    paths = read_paths(args.changed_files)
    print(describe_level(paths, lines), file=sys.stderr)
    if args.body_file:
        with open(args.body_file, encoding='utf-8') as handle:
            body = handle.read()
    else:
        body = os.environ.get(args.body_env, '')
    report = check(body, args.head_sha, review_steps(paths, lines))
    if report.ok:
        print('Review table OK: two passes in a row on the PR head, with every '
              f'reviewer required at level {report.level} '
              f'({", ".join(row_labels(report.reviewers))}), and no Blocker '
              'and no Important finding.')
        return 0
    for error in report.errors:
        print(f'::error title=Review table::{escape_command_data(error)}')
    return 1


if __name__ == '__main__':
    sys.exit(main())
