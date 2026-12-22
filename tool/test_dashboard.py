#!/usr/bin/env python3
"""Build the test dashboard: one static HTML page, readable without JavaScript.

Plan: docs/plans/2026-12-04-test-dashboard.md (lot 2). Inputs:
- the night's test report (tool/test_report.py, usually its `merge`);
- the compact history of past nights, updated by this tool (`--history`);
- the behaviour catalogue, docs/tests/behaviours.md, and the ceiling of
  High-risk behaviours without a test in tool/check-behaviours.ps1.

  page  --report <r.json> [--history <h.json>] [--night YYYY-MM-DD] -o <index.html>
        Adds the night to the history (written back in place), then writes the
        page. Without --history the page shows that night alone. A night older
        than the newest recorded one is refused.
  demo  -o <folder>   Invented history (30 nights), report (the night after)
        and their page, index.html: every block of the page shows.

Every number is computed here, once, so the page never shows two roundings of
the same value. Standard library only.
"""
import argparse
import datetime
import hashlib
import html
import json
import os
import random
import re
import shlex
import sys
from collections.abc import Callable
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_report  # noqa: E402  (LEVELS, the pyramid order)

ROOT = Path(__file__).resolve().parent.parent
CATALOGUE = ROOT / 'docs' / 'tests' / 'behaviours.md'
CHECK_SCRIPT = ROOT / 'tool' / 'check-behaviours.ps1'
# A proof `docs/tests/v1-acceptance#ID` cites a row of the phone acceptance sheet, not a test.
ACCEPTANCE_PROOF = 'docs/tests/v1-acceptance'
HISTORY_SCHEMA = 1
MAX_NIGHTS = 365
PAGE_NIGHTS = 30          # nights drawn on the page
FLAKY_WINDOW = 14         # recipe: >= 3 pass/fail flips in 14 nights is flaky
CHRONIC_NIGHTS = 7        # red this many nights in a row or more
DEMO_NIGHTS = 30          # nights in the demo history
BAND = 7                  # nights in a test's dot band

LEVEL_NAMES = {
    'unit': 'Unit', 'widget': 'Widget', 'data': 'Data', 'flow': 'Flow',
    'e2e': 'E2E', 'golden': 'Golden', 'server': 'Server',
}
# Kept in step with docs/tests/README.md, “Test report”.
NOT_MEASURED = ('Not measured yet: the database (B3), local Supabase (B4) and the iOS E2E '
                '(see docs/tests/README.md). Golden: its runs are in the separate test-report-golden '
                'report, not read here yet. Contract (B5): planned level, no test yet.')
PLATFORM_NAMES = {'host': 'host', 'deno': 'Deno', 'android': 'Android', 'ios': 'iOS'}
NO_FEATURE = 'No feature'   # the feature of a behaviour above every `## n.` heading
STATUS_CHAR = {'passed': 'P', 'failed': 'F', 'skipped': 'S'}
# behaviours.md, "Reading a row": the first symbol of the status column.
STATUSES = {
    '✅': 'verified', '🟡': 'partial', '🐞': 'known defect',
    '❌': 'not tested', '📵': 'device only', '⏳': 'not shipped yet',
}
TESTED = ('✅', '🟡', '🐞')       # a status whose line cites a proof
RISKS = {'H': 'high', 'M': 'medium', 'L': 'low'}
RISK_ORDER = {k: i for i, k in enumerate(RISKS)}   # H, M, L; an unknown risk comes last
# The overview's blocks, in their default order, with their titles. The reader can move, size, rename,
# remove and add them back in the page ("Customise", tool/test_dashboard_board.js).
# A generic block (MULTI) is named by its type here, by its settings in its title (BLOCK_TITLES).
BLOCKS = {
    'number': 'Number',
    'table': 'Table',
    'chart': 'Chart',
    'features': 'Coverage by feature',
    'list': 'List',
}
# The default layout: one entry per block, a row and a width (third, half, two or full of 6 columns), and
# for a generic block its settings and its preset: the name the reader saw it under, kept in the list of
# blocks they have seen (test_dashboard_board.js, `arrive`).
DEFAULT_LAYOUT = [
    {'id': 'bpyramid', 'type': 'table', 'preset': 'pyramid', 'width': 'full', 'row': 0,
     'opts': {'rows': 'pair', 'cols': 'measures'}},
    {'id': 'brate', 'type': 'chart', 'preset': 'rate', 'width': 'half', 'row': 1, 'opts': {'metric': 'rate'}},
    {'id': 'bverified', 'type': 'chart', 'preset': 'verified', 'width': 'half', 'row': 1,
     'opts': {'metric': 'verified'}},
    {'id': 'bfeatures', 'type': 'features', 'width': 'full', 'row': 2},
    {'id': 'bmatrix', 'type': 'table', 'preset': 'matrix', 'width': 'full', 'row': 3,
     'opts': {'rows': 'feature', 'cols': 'level', 'measure': 'behaviours'}},
    {'id': 'bchanges', 'type': 'list', 'preset': 'changes', 'width': 'half', 'row': 4,
     'opts': {'source': 'changes', 'count': 'all'}},
    {'id': 'berrors', 'type': 'list', 'preset': 'errors', 'width': 'half', 'row': 4,
     'opts': {'source': 'errors', 'count': '5'}},
    {'id': 'bflaky', 'type': 'list', 'preset': 'flaky', 'width': 'full', 'row': 5,
     'opts': {'source': 'flaky', 'count': '20'}},
]
# Presets of the first boards that left the default layout: the night's numbers now sit in the KPI row above
# the tabs (plan 2026-12-05-dashboard-example-look.md). A saved board keeps them; a Number block adds
# one back. A fixed history.
RETIRED = ('tiles',)
# Each block's settings (“Customise” → its menus), kept per block in the saved layout. The page holds
# every variant, the default one shown: `show` keeps the elements whose data-show-<name> is the value,
# `atleast` those whose data-atleast-<name> is at least the value, `limit` the first n of the elements
# marked data-item-<name> still shown. test_dashboard_board.js applies them. A data-show-<name> may list
# several values, separated by spaces: the element shows for each of them. `when` names the values of the
# block's other settings under which a menu shows (the others leave it without effect).
LIMITS = [('3', '3'), ('5', '5'), ('10', '10'), ('20', '20'), ('all', 'All')]
PERIODS = [('7', '7 nights'), ('14', '14 nights'), ('30', '30 nights')]
NUMBERS = [('all', 'Every number'), ('rate', 'Pass rate'), ('passed', 'Passed'), ('failed', 'Failed'),
           ('skipped', 'Skipped'), ('flaky', 'Flaky'), ('chronic', 'Chronic'),
           ('verified', 'Behaviours verified'), ('high', 'High risk, no test')]
CHARTS = [('rate', 'Pass rate'), ('verified', 'Behaviours verified')]
# The table's rows (key, label, words in its title), columns and measure (when the columns are a dimension).
TABLE_ROWS = [('feature', 'Feature', 'feature'), ('risk', 'Risk', 'risk'),
              ('pair', 'Level and platform', 'level and platform'), ('level', 'Level', 'level'),
              ('platform', 'Platform', 'platform')]
TABLE_COLS = [('measures', 'Measures'), ('level', 'Levels'), ('platform', 'Platforms')]
TABLE_MEASURES = [('behaviours', 'Behaviours tested'), ('tests', 'Tests'), ('failed', 'Failures'),
                  ('rate', 'Pass rate'), ('duration', 'Total time')]
# The list's sources: key, menu label, the card's title, and the note when nothing is left.
LIST_SOURCES = [('changes', 'New failures and recovered', 'Since the night before', 'Nothing new.'),
                ('new', 'New failures', 'New failures', 'No new failure tonight.'),
                ('recovered', 'Recovered', 'Recovered tests', 'No test recovered tonight.'),
                ('flaky', 'Flaky', 'Flaky tests', ''),
                ('chronic', 'Chronic', 'Chronic failures', ''),
                ('errors', 'Frequent errors', 'Most frequent errors', 'No failure tonight.')]
CHRONIC_VALUES = [('3', '≥ 3 nights'), ('5', '≥ 5 nights'), ('7', '≥ 7 nights')]
# The chart's filter: every test, a level or a platform (the rate only).
FILTERS = ([('all', 'Every test')] + [(k, f'Level: {v}') for k, v in LEVEL_NAMES.items()]
           + [(k, f'Platform: {v}') for k, v in PLATFORM_NAMES.items()])
OPTIONS = {
    'number': {
        'metric': {'label': 'Number', 'kind': 'show', 'default': 'all', 'values': NUMBERS},
        'flips': {'label': 'Flaky', 'kind': 'show', 'default': '3', 'when': {'metric': ['all', 'flaky']},
                  'values': [('2', '≥ 2 flips'), ('3', '≥ 3 flips'), ('4', '≥ 4 flips')]},
        'chronic': {'label': 'Chronic', 'kind': 'show', 'default': str(CHRONIC_NIGHTS),
                    'when': {'metric': ['all', 'chronic']},
                    'values': CHRONIC_VALUES},
    },
    'chart': {
        'metric': {'label': 'Measure', 'kind': 'show', 'default': 'rate', 'values': CHARTS},
        'filter': {'label': 'Filter', 'kind': 'show', 'default': 'all', 'values': FILTERS,
                   'when': {'metric': ['rate']}},
        'period': {'label': 'Period', 'kind': 'show', 'default': '30', 'values': PERIODS},
    },
    'table': {
        'rows': {'label': 'Rows', 'kind': 'show', 'default': 'feature', 'values': [(k, v) for k, v, _ in TABLE_ROWS]},
        'cols': {'label': 'Columns', 'kind': 'show', 'default': 'level', 'values': TABLE_COLS},
        'measure': {'label': 'Measure', 'kind': 'show', 'default': 'behaviours', 'values': TABLE_MEASURES,
                    'when': {'cols': ['level', 'platform']}},
    },
    'list': {
        'source': {'label': 'List', 'kind': 'show', 'default': 'changes', 'values': [(k, v) for k, v, _, _ in LIST_SOURCES]},
        'flips': {'label': 'Flips', 'kind': 'atleast', 'default': '2', 'when': {'source': ['flaky']},
                  'values': [('2', '≥ 2'), ('3', '≥ 3'), ('4', '≥ 4')]},
        'nights': {'label': 'Red for', 'kind': 'atleast', 'default': str(CHRONIC_NIGHTS),
                   'when': {'source': ['chronic']}, 'values': CHRONIC_VALUES},
        'count': {'label': 'Count', 'kind': 'limit', 'default': '10', 'values': LIMITS},
    },
}
# The blocks of the first board (lot A). A reader whose saved layout predates a later block gets that block
# once, at the end of their board (test_dashboard_board.js, `arrive`). A fixed history: never add later
# blocks here.
FIRST_BLOCKS = ('tiles', 'pyramid', 'rate', 'verified', 'features', 'changes', 'flaky')
# Generic blocks: the board can hold several of each, each with its settings.
MULTI = ('number', 'chart', 'table', 'list')
# Blocks that became a generic block with settings (plan 2026-12-05-dashboard-generic-widgets.md): a saved
# layout reads them as their new block, the preset's settings on top of their own, and its `defaults` where
# it has none (the old block's defaults, which the generic block does not share). A fixed history.
RENAMED = {
    'pyramid': {'type': 'table', 'opts': {'rows': 'pair', 'cols': 'measures'}},
    'matrix': {'type': 'table', 'opts': {'cols': 'level', 'measure': 'behaviours'}},
    'tiles': {'type': 'number', 'opts': {'metric': 'all'}},
    'rate': {'type': 'chart', 'opts': {'metric': 'rate'}},
    'verified': {'type': 'chart', 'opts': {'metric': 'verified'}},
    'changes': {'type': 'list', 'opts': {'source': 'changes'}, 'defaults': {'count': 'all'}},
    'errors': {'type': 'list', 'opts': {'source': 'errors'}, 'defaults': {'count': '5'}},
    'flaky': {'type': 'list', 'opts': {'source': 'flaky'}, 'defaults': {'count': '20'}},
}
# The title of a generic block, by the value of its settings (a title's spans show as the settings say).
BLOCK_TITLES = {
    'number': {'metric': [('all', 'Tonight’s numbers')] + NUMBERS[1:]},
    'chart': {'metric': [('rate', 'Pass rate, night after night'),
                         ('verified', 'Behaviours verified, night after night')]},
    'list': {'source': [(k, title) for k, _, title, _ in LIST_SOURCES]},
}
# The pyramid levels of the feature × level table, in order (test_report.LEVELS without server). A
# behaviour's proofs cite test/…_test.dart files (golden counts once they cite test/golden/ tests),
# patrol_test/…_test.dart files (E2E) or a row of the phone acceptance sheet, which no level counts.
MATRIX_LEVELS = (('unit', 'Unit'), ('widget', 'Widget'), ('data', 'Integration'), ('flow', 'Flow'),
                 ('e2e', 'E2E'), ('golden', 'Golden'))
# The colour of each level in the stacked bar, light and dark: the reference palette of Claude's dataviz skill, in
# an order whose neighbours stay apart for colour-blind readers (checked with that skill's validate_palette.js on
# the light and dark bases only, not on each named theme; Thomas: unit in yellow, integration in green). Some are
# under 3:1 on the light surface: each bar writes its counts by level under it, and the legend names the colours.
LEVEL_COLOURS = {'unit': ('#f2a600', '#d28e05'), 'widget': ('#ee7fac', '#e24d8b'), 'data': ('#008a17', '#0aac23'),
                 'flow': ('#257de0', '#338ced'), 'e2e': ('#f47230', '#e76624'), 'golden': ('#6a4ce2', '#9887ef')}
# The words of the table's title by its measure, and its notes.
TABLE_TITLES = [('behaviours', 'Coverage'), ('tests', 'Tests'), ('failed', 'Failures'), ('rate', 'Pass rate'),
                ('duration', 'Test time')]
PYRAMID_NOTE = ('Total time: the sum of the tests’ times (files run in parallel, so the job is shorter). '
                'Rate: passed / (passed + failed). ' + html.escape(NOT_MEASURED, quote=True))
TESTED_NOTE = ('Behaviours tested: n / N = behaviours of the row with at least one test, cited by their proofs in '
               '<code>docs/tests/behaviours.md</code>, that ran tonight (passed or failed). '
               'No behaviour: tests no proof cites.')
PROVEN_NOTE = ('A test counts in the row of each feature (or risk) it proves a behaviour of, as cited by the proofs '
               'of <code>docs/tests/behaviours.md</code>; the total counts it once. No behaviour: tests no proof cites.')
PROVEN_ROWS_NOTE = ('A test counts in the row of each feature (or risk) it proves a behaviour of, as cited by the '
                    'proofs of <code>docs/tests/behaviours.md</code>: the rows do not add up. '
                    'No behaviour: tests no proof cites.')
BY_TEST_NOTE = ('Rows by level or platform: N = every behaviour of the catalogue; n = the behaviours with a test of '
                'this row (and, by platform, of this column) that ran tonight, at the behaviour’s lowest level of the '
                'pyramid.')
BEHAVIOURS_NOTE = ('By behaviour: n / N = behaviours of the row with at least one test, cited by their '
                   'proofs in <code>docs/tests/behaviours.md</code>, that ran tonight (passed or failed; a skipped test '
                   'does not count). One bar per row: a behaviour counts once, in the lowest level of the pyramid '
                   'that tests it (tested by a unit and an integration test, it counts in Unit). Golden stays at 0 '
                   'while the dashboard does not read the <code>test-report-golden</code> report: the nightly '
                   'flutter run only skips those tests. E2E counts the tests of <code>patrol_test/</code> the proofs '
                   'cite. A behaviour proved only by the phone acceptance sheet '
                   '(<code>docs/tests/v1-acceptance.md</code>) has no test here. Integration = the pyramid’s '
                   '“Data” level (<code>test/integration/</code>). A line-coverage measure will come once a '
                   'files → feature table exists.')
PLATFORM_BEHAVIOURS_NOTE = ('By behaviour: n / N = behaviours of the row with at least one test of this platform, '
                            'cited by their proofs in <code>docs/tests/behaviours.md</code>, that ran tonight (passed or '
                            'failed; a skipped test does not count). A behaviour counts in every platform with a test '
                            'of its lowest level of the pyramid; a test higher up only revalidates and counts nowhere. '
                            'Tests of <code>test/</code> run on the host, those of <code>patrol_test/</code> on '
                            'Android; no proof cites a server test.')
BOARD_JS = Path(__file__).resolve().parent / 'test_dashboard_board.js'
# The look of the dashboard Thomas provided, verbatim: its stylesheet (dashboard.css) and its named themes
# (themes.css, without the secret themes). The page's own CSS (CSS below) comes after them.
EXAMPLE_CSS = Path(__file__).resolve().parent / 'test_dashboard_example.css'
THEMES_CSS = Path(__file__).resolve().parent / 'test_dashboard_themes.css'
THEME_KEY = 'ponderin-tests:theme'   # the same key as in test_dashboard_board.js
# Colour themes, from the dashboard Thomas provided (themes.css): id, label, light or dark, and the colours
# ground, surface, ink, muted, hair, accent, pass, fail, warn, idle.
PALETTES = [
    ('solarized-light', 'Solarized Light', 'light',
     '#eee8d5 #fdf6e3 #073642 #586e75 #e2dabf #268bd2 #6f8a00 #dc322f #b58900 #93a1a1'),
    ('solarized-dark', 'Solarized Dark', 'dark',
     '#002b36 #073642 #eee8d5 #93a1a1 #1a4b56 #268bd2 #859900 #dc322f #b58900 #839496'),
    ('github-light', 'GitHub Light', 'light',
     '#f6f8fa #ffffff #1f2328 #59636e #d1d9e0 #0969da #1a7f37 #d1242f #9a6700 #818b98'),
    ('github-dark', 'GitHub Dark', 'dark',
     '#010409 #0d1117 #e6edf3 #9198a1 #30363d #4493f8 #3fb950 #f85149 #d29922 #9198a1'),
    ('monokai', 'Monokai', 'dark',
     '#1e1f1c #272822 #f8f8f2 #a59f85 #3e3d32 #66d9ef #a6e22e #f92672 #e6db74 #75715e'),
    ('dracula', 'Dracula', 'dark',
     '#21222c #282a36 #f8f8f2 #a4a9cc #3b3e51 #bd93f9 #50fa7b #ff5555 #f1fa8c #6272a4'),
    ('nord', 'Nord', 'dark',
     '#2e3440 #3b4252 #eceff4 #b2bccd #4c566a #88c0d0 #a3be8c #bf616a #ebcb8b #81a1c1'),
    ('gruvbox', 'Gruvbox', 'dark',
     '#1d2021 #282828 #ebdbb2 #a89984 #3c3836 #83a598 #b8bb26 #fb4934 #fabd2f #928374'),
    ('one-dark', 'One Dark', 'dark',
     '#21252b #282c34 #dcdfe4 #9da5b4 #3a3f4b #61afef #98c379 #e06c75 #e5c07b #7f848e'),
    ('high-contrast', 'High contrast', 'dark',
     '#000000 #0b0b0b #ffffff #d6d6d6 #6f6f6f #38e1ff #3dff6e #ff5c5c #ffe14d #c0c0c0'),
]
# The base colours of dashboard.css: light (the default) and dark (also the default when the system is
# dark), with the background of risky rows they keep (its --fail-soft).
BASE_PALETTES = [
    ('light', 'Light', 'light', '#eef1f6 #ffffff #1b2436 #5c6678 #e0e5ee #2b5c8a #2e9e6b #d8434f #db8b17 #8a94a6',
     {'risk': '#fdecec'}),
    ('dark', 'Dark', 'dark', '#10151d #18202b #e5eaf2 #9aa5b6 #2a3442 #6fa3d6 #4cc28b #f06a73 #eca73f #8a94a6',
     {'risk': '#3b1d22'}),
]
TEXT_CONTRAST = 4.5       # WCAG AA for body text: every text ink against the backgrounds it sits on
THEMES = [('', 'System')] + [(i, label) for i, label, *_ in BASE_PALETTES + PALETTES]
THEME_BASES = {i: scheme for i, _, scheme, *_ in PALETTES}   # a named theme's base, light or dark
# The “Display” menu's groups of themes, as in the example.
THEME_GROUPS = [('Default', [('', 'System')] + [(i, label) for i, label, *_ in BASE_PALETTES]),
                ('Light', [(i, label) for i, label, scheme, *_ in PALETTES if scheme == 'light']),
                ('Dark', [(i, label) for i, label, scheme, *_ in PALETTES if scheme == 'dark'])]
MONTHS = ('January', 'February', 'March', 'April', 'May', 'June', 'July',
          'August', 'September', 'October', 'November', 'December')


# ---------------------------------------------------------------- numbers

def percent(part: int, whole: int) -> float | None:
    """One rounding for the whole page: one decimal, None when nothing ran."""
    return round(100 * part / whole, 1) if whole else None


def show_percent(value: float | None) -> str:
    return '—' if value is None else f'{value:.1f}%'


def show_duration(ms: int) -> str:
    if ms < 1000:
        return f'{ms} ms'
    seconds = ms / 1000
    if seconds < 120:
        return f'{seconds:.1f} s'
    return f'{int(seconds // 60)} min {int(seconds % 60):02d} s'


def long_date(night: str) -> str:
    day = datetime.date.fromisoformat(night)
    return f'{day.day} {MONTHS[day.month - 1]} {day.year}'


def pass_rate(passed: int, failed: int) -> float | None:
    """Recipe: passed / executed; a skipped test is neither."""
    return percent(passed, passed + failed)


# ------------------------------------------------------------- catalogue

def read_catalogue(path: Path) -> list[dict]:
    """Every behaviour row, with its feature (the `## n. Title` above it)."""
    feature = NO_FEATURE
    rows: list[dict] = []
    for line in path.read_text(encoding='utf-8').splitlines():
        heading = re.match(r'^##\s+\d+\.\s+(.*)$', line)
        if heading:
            feature = heading.group(1).strip()
            continue
        if not re.match(r'^\|\s*[A-Z]+-\d+\s*\|', line):
            continue
        cells = [c.strip() for c in line.strip().strip('|').split('|')]
        if len(cells) != 5:
            continue
        identifier, behaviour, risk, status_cell, proof_cell = cells
        symbol = status_cell[:1]
        rows.append({
            'id': identifier, 'feature': feature, 'text': behaviour, 'risk': risk,
            'status': symbol if symbol in STATUSES else '?',
            'note': status_cell[1:].strip(),
            'proofs': re.findall(r'`([^`#]+)#([^`]+)`', proof_cell),
        })
    return rows


def read_ceiling(path: Path) -> int | None:
    match = re.search(r'\[int\]\$MaxHighUntested\s*=\s*(\d+)', path.read_text(encoding='utf-8'))
    return int(match.group(1)) if match else None


def proof_test_file(file: str) -> str | None:
    """The test file a proof cites, or None for a row of the phone acceptance sheet."""
    if file == ACCEPTANCE_PROOF:
        return None
    return f'{file}_test.dart' if file.startswith('patrol_test/') else f'test/{file}_test.dart'


def link_behaviours(rows: list[dict], tests: list[dict]) -> dict[str, list[str]]:
    """Behaviour id → keys of tonight's tests that its proofs cite.

    A proof `folder/file#fragment` names test/folder/file_test.dart (or
    patrol_test/file_test.dart when it starts with patrol_test/) and a
    literal piece of a test or group title (behaviours.md, "Proof").
    """
    by_file: dict[str, list[dict]] = {}
    for test in tests:
        by_file.setdefault(test['file'], []).append(test)
    links: dict[str, list[str]] = {}
    for row in rows:
        keys: list[str] = []
        for file, fragment in row['proofs']:
            for test in by_file.get(proof_test_file(file), []):
                if fragment in test['name'] and test['key'] not in keys:
                    keys.append(test['key'])
        links[row['id']] = keys
    return links


def matrix_cell(part: int, whole: int, meter: bool = True) -> str:
    share = percent(part, whole)
    width = 0 if share is None else share
    bar = f'<span class="meter" aria-hidden="true"><span style="width:{width:.1f}%"></span></span>' if meter else ''
    return (f'<td class="num cell"><span>{part} / {whole}</span> <span class="muted small">{esc(show_percent(share))}'
            f'</span>{bar}</td>')


def coverage(rows: list[dict], links: dict[str, list[str]], results: dict[str, str]) -> dict:
    """Per feature of the catalogue. (The table counts behaviours by level: `build`, `dimension_table`.)"""
    features: dict[str, dict] = {}
    for row in rows:
        feature = features.setdefault(row['feature'], {
            'name': row['feature'], 'total': 0, 'tested': 0, 'verified': 0,
            'high_untested': [], 'failing': [], 'rows': []})
        feature['total'] += 1
        feature['tested'] += row['status'] in TESTED
        feature['verified'] += row['status'] == '✅'
        if row['risk'] == 'H' and row['status'] == '❌':
            feature['high_untested'].append(row['id'])
        linked = links.get(row['id'], [])
        if any(results.get(key) == 'failed' for key in linked):
            feature['failing'].append(row['id'])
        feature['rows'].append(row)
    total = len(rows)
    return {
        'total': total,
        'tested': sum(f['tested'] for f in features.values()),
        'verified': sum(f['verified'] for f in features.values()),
        'high_untested': sum(len(f['high_untested']) for f in features.values()),
        'features': list(features.values()),
    }


# --------------------------------------------------------------- history

def empty_history() -> dict:
    return {'schema': HISTORY_SCHEMA, 'tests': [], 'nights': []}


def add_night(history: dict, report: dict, night: str, cover: dict) -> dict:
    """Recipe §2: one line per night, one character per test; newest first.

    A night already recorded is replaced (a rerun of the same night).
    """
    if history.get('schema') != HISTORY_SCHEMA:
        raise SystemExit(f'unknown history schema {history.get("schema")!r}')
    tests = list(history['tests'])
    index = {t['key']: i for i, t in enumerate(tests)}
    for test in report['tests']:
        if test['key'] not in index:
            index[test['key']] = len(tests)
            tests.append({'key': test['key'], 'n': test['name'], 'f': test['file'],
                          'l': test['level'], 'p': test['platform']})
    line = ['-'] * len(tests)
    for test in report['tests']:
        line[index[test['key']]] = STATUS_CHAR[test['status']]
    entry = {
        'night': night, 'run': report.get('run_url', ''), 'commit': report.get('commit', ''),
        's': ''.join(line),
        'levels': [{k: lvl[k] for k in ('level', 'platform', 'tests', 'passed', 'failed',
                                         'skipped', 'duration_ms')} for lvl in report['levels']],
        'coverage': {k: cover[k] for k in ('total', 'tested', 'verified', 'high_untested')},
    }
    nights = [dict(n) for n in history['nights'] if n['night'] != night]
    nights = sorted([entry, *nights], key=lambda n: n['night'], reverse=True)[:MAX_NIGHTS]
    return compact({'schema': HISTORY_SCHEMA, 'tests': tests, 'nights': nights})


def compact(history: dict) -> dict:
    """Pad every night to the test list, then drop tests no kept night ran."""
    count = len(history['tests'])
    lines = [n['s'].ljust(count, '-') for n in history['nights']]
    keep = [i for i in range(count) if any(line[i] != '-' for line in lines)]
    history['tests'] = [history['tests'][i] for i in keep]
    for night, line in zip(history['nights'], lines):
        night['s'] = ''.join(line[i] for i in keep)
    return history


def series(history: dict) -> dict[str, str]:
    """Test key → its characters, newest night first."""
    lines = [n['s'] for n in history['nights']]
    return {t['key']: ''.join(line[i] for line in lines)
            for i, t in enumerate(history['tests'])}


def streak(chars: str) -> int:
    count = 0
    for char in chars:
        if char != 'F':
            break
        count += 1
    return count


def flips(chars: str, window: int = FLAKY_WINDOW) -> int:
    ran = [c for c in chars[:window] if c in 'PF']
    return sum(1 for a, b in zip(ran, ran[1:]) if a != b)


# -------------------------------------------------------------- failures

def scrub(text: str) -> str:
    """Remove what must not reach a public page: e-mails, URLs, tokens."""
    text = re.sub(r'\beyJ[\w-]+\.[\w-]+\.[\w-]+', '<token>', text or '')
    text = re.sub(r'\bsb_(secret|publishable)_[\w-]+', '<token>', text)
    text = re.sub(r'\bBearer\s+\S+', 'Bearer <token>', text, flags=re.I)
    text = re.sub(r'\b[a-z][a-z0-9+.-]*://[^\s\'"<>]+', '<url>', text, flags=re.I)
    text = re.sub(r'[\w.+-]+@[\w-]+\.[\w.]+', '<e-mail>', text)
    # A Supabase project host without a scheme (its reference is a secret).
    return re.sub(r'\b[\w-]+\.supabase\.(co|in|com)\b', '<host>', text, flags=re.I)


def shown_message(test: dict) -> str:
    """The message the page shows: scrubbed, and never an E2E one.

    E2E messages come from runs on the hosted Supabase project with real test
    accounts; the page, published on GitHub Pages, keeps only their signature
    (docs/tests/README.md, "Nightly publication")."""
    if test.get('level') == 'e2e':
        return ''
    return scrub(test.get('message', ''))


def signature(message: str) -> str:
    """Recipe §5: drop what changes from run to run before grouping."""
    first = (message or '').strip().splitlines()[0] if (message or '').strip() else '(no message)'
    text = scrub(first)
    text = re.sub(r'(/[\w.-]+)+(:\d+)*', '<path>', text)
    text = re.sub(r'\b[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}\b', '<id>', text)
    # A hex id holds at least one letter a-f; plain numbers become <n> whatever their length.
    text = re.sub(r'\b(?=[0-9a-f]*[a-f])(?=[0-9a-f]*\d)[0-9a-f]{8,}\b', '<id>', text)
    text = re.sub(r'\d+', '<n>', text)
    return text[:200]


def base_name(test: dict) -> str:
    """The test name without the ` #n` that test_report.unique_keys may add."""
    return re.sub(r' #\d+$', '', test['name'])


def is_broken(test: dict) -> bool:
    """A synthetic entry for a runner that failed or wrote no result."""
    return base_name(test) in (test_report.NO_RESULTS, test_report.RUNNER_FAILED)


def rerun(test: dict) -> str:
    """A shell command to rerun one test (the whole suite for a broken run)."""
    name = base_name(test)
    whole = is_broken(test)
    file = test['file']
    if test['platform'] == 'host':
        return f'flutter test {shlex.quote(file)}' + ('' if whole else f' --plain-name {shlex.quote(name)}')
    if test['level'] == 'server':
        local = file.removeprefix('supabase/functions').removeprefix('/')
        return ('cd supabase/functions && deno test --config deno.json --frozen --allow-env'
                + (f' {shlex.quote(local)}' if local else '')
                + ('' if whole else f' --filter {shlex.quote(name)}'))
    if test['level'] == 'e2e':
        # As docs/tests/README.md runs a suite locally: test accounts and a device.
        return (f'patrol test --target {shlex.quote(file)} '
                '--dart-define-from-file=test.accounts.env.json -d <device-id>')
    return file


def anchor(key: str) -> str:
    return 't-' + hashlib.sha256(key.encode('utf-8')).hexdigest()[:10]


# ---------------------------------------------------------------- render

def esc(value) -> str:
    return html.escape(str(value), quote=True)


def svg_line(points: list[tuple[str, float | None]], width: int, height: int,
             label: str, compact_mode: bool = False) -> str:
    """A single-series line, oldest night on the left; <title> on each point."""
    values = [(n, v) for n, v in points if v is not None]
    if len(values) < 2:
        return f'<p class="muted">{esc(label)}: not enough nights yet.</p>'
    pad_l, pad_r, pad_t, pad_b = (2, 2, 4, 4) if compact_mode else (40, 12, 12, 26)
    lowest = min(v for _, v in values)
    # The scale starts at the round ten under the lowest value, never above 90.
    low = 0.0 if compact_mode else float(min(90, int(lowest) // 10 * 10))
    if compact_mode:
        low = max(0.0, lowest - 1)
    high = 100.0
    span = (high - low) or 1
    step = (width - pad_l - pad_r) / max(1, len(points) - 1)

    def x(i: int) -> float:
        return pad_l + i * step

    def y(v: float) -> float:
        return pad_t + (high - v) / span * (height - pad_t - pad_b)

    parts = [f'<svg class="chart" viewBox="0 0 {width} {height}" role="img" aria-label="{esc(label)}">']
    if not compact_mode:
        for tick in (low, (low + high) / 2, high):
            parts.append(f'<line class="grid" x1="{pad_l}" x2="{width - pad_r}" y1="{y(tick):.1f}" y2="{y(tick):.1f}"/>')
            parts.append(f'<text class="tick" x="{pad_l - 6}" y="{y(tick) + 4:.1f}" text-anchor="end">{tick:.0f}%</text>')
        first, last = points[0][0], points[-1][0]
        parts.append(f'<text class="tick" x="{pad_l}" y="{height - 6}">{esc(first[5:])}</text>')
        parts.append(f'<text class="tick" x="{width - pad_r}" y="{height - 6}" text-anchor="end">{esc(last[5:])}</text>')
    path, pen = [], 'M'
    for i, (_, value) in enumerate(points):
        if value is None:
            pen = 'M'
            continue
        path.append(f'{pen}{x(i):.1f},{y(value):.1f}')
        pen = 'L'
    parts.append(f'<path class="line" d="{" ".join(path)}"/>')
    for i, (night, value) in enumerate(points):
        # A sparkline marks only its last night; the full chart marks each one.
        if value is not None and (not compact_mode or i == len(points) - 1):
            radius = 2.5 if compact_mode else 4
            parts.append(f'<circle class="dot" cx="{x(i):.1f}" cy="{y(value):.1f}" r="{radius}">'
                         f'<title>{esc(night)}: {esc(show_percent(value))}</title></circle>')
    parts.append('</svg>')
    return ''.join(parts)


def band(chars: str) -> str:
    """The last nights of a test as dots, oldest on the left."""
    names = {'P': ('ok', 'passed'), 'F': ('ko', 'failed'), 'S': ('skip', 'skipped'),
             '-': ('none', 'absent')}
    dots, words = [], []
    for char in reversed(chars[:BAND].ljust(BAND, '-')):
        css, word = names.get(char, names['-'])
        dots.append(f'<span class="pip {css}" title="{word}"></span>')
        words.append(word)
    summary = f'Last {BAND} nights, oldest first: {", ".join(words)}'
    return f'<span class="band" role="img" aria-label="{summary}">{"".join(dots)}</span>'


def flag(mark: str, text: str) -> str:
    """Red text with its mark, so the colour is never the only signal; empty without text."""
    return f'<span class="flag">{mark} {esc(text)}</span>' if text else ''


def shows(block: str, values: dict[str, str], opts: dict[str, str] | None = None) -> str:
    """The attributes of an element shown for these values of `show` settings (each value may list several,
    separated by spaces): hidden unless every setting, as `opts` sets it or by default, is among them."""
    def chosen(name: str) -> str:
        return (opts or {}).get(name, OPTIONS[block][name]['default'])
    hidden = '' if all(chosen(n) in v.split(' ') for n, v in values.items()) else ' hidden'
    return ''.join(f' data-show-{n}="{esc(v)}"' for n, v in values.items()) + hidden


def variant(block: str, name: str, value: str, opts: dict[str, str] | None = None) -> str:
    """The attributes of one variant of a `show` setting: hidden unless it is the one chosen."""
    return shows(block, {name: value}, opts)


def decide(block: str, entries: list[dict], opts: dict[str, str] | None = None) -> tuple[list[bool], dict[str, bool]]:
    """Which marked elements a block's settings hide, and for each `limit` setting whether it keeps none:
    each entry has `show` (setting → values separated by spaces), `atleast` (setting → number) and `items`
    (the limit settings it counts for). Mirrors decide() in tool/test_dashboard_board.js."""
    spec = OPTIONS[block]

    def value(name: str) -> str:
        return (opts or {}).get(name, spec[name]['default'])
    hidden = [any(n in spec and value(n) not in str(v).split(' ') for n, v in e.get('show', {}).items())
              or any(n in spec and v < int(value(n)) for n, v in e.get('atleast', {}).items()) for e in entries]
    empty = {}
    for name, option in spec.items():
        if option['kind'] != 'limit':
            continue
        cap = float('inf') if value(name) == 'all' else int(value(name))
        kept = 0
        for i, e in enumerate(entries):
            if name not in e.get('items', []):
                continue
            if not hidden[i] and kept >= cap:
                hidden[i] = True
            kept += not hidden[i]
        empty[name] = kept == 0
    return hidden, empty


# A platform's name on its own (a header): “Host”, not “host”; the others as in PLATFORM_NAMES (“iOS”).
PLATFORM_HEADERS = {**PLATFORM_NAMES, 'host': 'Host'}


def platform_label(key: str) -> str:
    return PLATFORM_HEADERS.get(key, key)


def platform_order(present: set, every_known: bool) -> list[str]:
    """Platforms in PLATFORM_NAMES order, then the unknown ones in the report; every known one if `every_known`."""
    return [k for k in PLATFORM_NAMES if every_known or k in present] + sorted(present - set(PLATFORM_NAMES))


def row_key_of(level: dict, dim: str):
    """A line of the report's levels (or of a night's) under a test dimension of the table."""
    return (level['level'], level['platform']) if dim == 'pair' else level[dim]


def tile(label: str, value: str, detail: str = '', css: str = '') -> str:
    return (f'<div class="tile {css}"><p class="tile-label">{esc(label)}</p>'
            f'<p class="tile-value">{value}</p><p class="tile-detail">{detail}</p></div>')


def kpi(key: str, label: str, value: str, sub: str = '', css: str = 'idle', bar: str = '') -> str:
    """A tile of the KPI row (the example's markup): `css` its colour (pass, fail, warn, crit, idle), `bar` the
    ratio bar's HTML."""
    return (f'<div data-kpi="{key}" class="kpi k-{css}"><div class="lbl">{esc(label)}</div>'
            f'<div class="val">{value}</div>{bar}<div class="sub">{sub}</div></div>')


def level_name(level: dict) -> str:
    return (f'{esc(LEVEL_NAMES.get(level["level"], level["level"]))} '
            f'<span class="muted">· {esc(PLATFORM_NAMES.get(level["platform"], level["platform"]))}</span>')


def night_totals(night: dict) -> tuple[int, int, int]:
    """Passed, failed and skipped tests of a recorded night."""
    return tuple(sum(int(l[k]) for l in night['levels']) for k in ('passed', 'failed', 'skipped'))


def night_rate(night: dict) -> float | None:
    passed, failed, _ = night_totals(night)
    return pass_rate(passed, failed)


def is_ci_url(url) -> bool:
    return isinstance(url, str) and url.startswith('https://github.com/')


def ci_link(url, text: str) -> str:
    """A link to a CI run, only toward GitHub: anything else stays plain text."""
    if is_ci_url(url):
        return f'<a href="{esc(url)}">{esc(text)}</a>'
    return ''


def rgb(colour: str) -> tuple[int, int, int]:
    return int(colour[1:3], 16), int(colour[3:5], 16), int(colour[5:7], 16)


def mix(a: str, b: str, share: float) -> str:
    """`share` of colour a, the rest of b (sRGB, like CSS color-mix)."""
    return '#' + ''.join(f'{round(x * share + y * (1 - share)):02x}' for x, y in zip(rgb(a), rgb(b)))


def contrast(a: str, b: str) -> float:
    """WCAG contrast ratio of two #rrggbb colours."""
    def luminance(colour: str) -> float:
        c = [v / 255 for v in rgb(colour)]
        c = [v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4 for v in c]
        return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
    hi, lo = sorted((luminance(a), luminance(b)), reverse=True)
    return (hi + 0.05) / (lo + 0.05)


def readable(colour: str, ink: str, backgrounds: list[str]) -> str:
    """`colour`, moved towards the text colour until it reads on every background."""
    for step in range(21):
        out = mix(ink, colour, step / 20)
        if all(contrast(out, bg) >= TEXT_CONTRAST for bg in backgrounds):
            return out
    return ink


def theme_vars() -> dict[str, dict[str, str]]:
    """The page's variables per theme. Bright colours stay for marks (bars, dots, borders); text gets inks
    that keep TEXT_CONTRAST on the surface and on the red background of risky rows."""
    out = {}
    for name, _, scheme, colours, *keep in BASE_PALETTES + PALETTES:
        fixed = keep[0] if keep else {}
        ground, surface, ink, muted, hair, accent, ok, ko, warn, idle = colours.split()
        risk = fixed.get('risk', mix(ko, surface, 0.16))
        backgrounds = [surface, risk, ground]
        out[name] = {
            'color-scheme': scheme, '--page': ground, '--surface': surface, '--ink': ink,
            '--ink2': readable(muted, ink, backgrounds), '--grid': hair, '--axis': idle, '--series': accent,
            '--link': readable(accent, ink, backgrounds), '--good': ok,
            '--good-ink': readable(fixed.get('good-ink', ok), ink, backgrounds), '--warn': warn, '--bad': ko,
            '--bad-ink': readable(fixed.get('bad-ink', ko), ink, backgrounds),
            '--ring': fixed.get('ring', hair), '--risk': risk,
        }
    return out


# The page's own variables, on top of those dashboard.css and themes.css set (--ground, --surface, --ink…).
OWN_VARS = ('--page', '--ink2', '--axis', '--series', '--link', '--good', '--good-ink', '--bad', '--bad-ink',
            '--ring', '--risk')


def theme_css() -> str:
    """The page's own colours for each theme (CSS), with the selectors of dashboard.css: the light base, the
    dark one (the system's or chosen), then the named themes."""
    rules = {name: ';'.join(f'{k}:{v}' for k, v in values.items() if k in OWN_VARS)
             for name, values in theme_vars().items()}
    # the levels' colours follow the base only: a named theme keeps its base's (THEME_BASES)
    for base, step in (('light', 0), ('dark', 1)):
        rules[base] += ''.join(f';--lv-{k}:{pair[step]}' for k, pair in LEVEL_COLOURS.items())
    return (f':root{{{rules["light"]}}}'
            f'@media (prefers-color-scheme:dark){{:root:not([data-theme="light"]){{{rules["dark"]}}}}}'
            f':root[data-theme="dark"]{{{rules["dark"]}}}'
            + ''.join(f':root[data-palette="{name}"]{{{rule}}}' for name, rule in rules.items()
                      if name not in ('light', 'dark')))


def stylesheet() -> str:
    """The page's CSS: the example's two sheets, verbatim, then the page's colours and its own rules."""
    sheets = [EXAMPLE_CSS.read_text(encoding='utf-8'), THEMES_CSS.read_text(encoding='utf-8')]
    if any('</style' in sheet.lower() for sheet in sheets):
        raise ValueError('a stylesheet cannot be inlined: it contains </style')
    return ''.join(sheets) + theme_css() + CSS


def board(blocks: dict[str, list[str]], cards: dict[str, Callable[[dict[str, str], bool], str]]) -> str:
    """The overview: its blocks in the default layout (the page as read without JavaScript), the layout
    itself for tool/test_dashboard_board.js, and that script, which lets the reader change it. `blocks`
    holds the HTML of a block, `cards` makes the card of a generic block (MULTI) for its settings, every variant in it or only those
    chosen; the script clones a type's <template> for each of its blocks."""
    if not set(RETIRED) <= set(RENAMED):
        raise ValueError('RETIRED names a preset RENAMED does not know')
    if {b['type'] for b in DEFAULT_LAYOUT} - set(MULTI) != set(blocks) or set(cards) != set(MULTI):
        raise ValueError('every block of the overview needs a place in DEFAULT_LAYOUT, and only those')
    if not {RENAMED.get(b, {'type': b})['type'] for b in FIRST_BLOCKS} <= set(blocks) | set(cards):
        raise ValueError('FIRST_BLOCKS names a block the overview does not have')
    out = [f'<div id="board" data-first-blocks="{" ".join(FIRST_BLOCKS)}" data-multi="{" ".join(MULTI)}">']
    for row in sorted({b['row'] for b in DEFAULT_LAYOUT}):
        out.append('<div class="board-row">')
        for b in DEFAULT_LAYOUT:
            if b['row'] == row:
                card = cards[b['type']](b.get('opts', {}), False) if b['type'] in cards else ''.join(blocks[b['type']])
                out.append(f'<div class="slot w-{b["width"]}">{card}</div>')
        out.append('</div>')
    out.append('</div>')
    out.extend(f'<template id="block-{kind}">{cards[kind]({}, True)}</template>' for kind in MULTI)
    layout = json.dumps(DEFAULT_LAYOUT, ensure_ascii=False).replace('<', '\\u003c')
    out.append(f'<script id="board-default" type="application/json">{layout}</script>')
    options = json.dumps(OPTIONS, ensure_ascii=False).replace('<', '\\u003c')
    out.append(f'<script id="board-options" type="application/json">{options}</script>')
    renamed = json.dumps(RENAMED, ensure_ascii=False).replace('<', '\\u003c')
    out.append(f'<script id="board-renamed" type="application/json">{renamed}</script>')
    script = BOARD_JS.read_text(encoding='utf-8')
    # Either would end the inline script early, or make the browser read past its end.
    if any(mark in script.lower() for mark in ('</script', '<script', '<!--')):
        raise ValueError(f'{BOARD_JS.name} cannot be inlined: it contains <script, </script or <!--')
    out.append(f'<script>{script}</script>')
    return ''.join(out)


def build(report: dict, history: dict, rows: list[dict], ceiling: int | None, night: str) -> str:
    """The page of `night`, which must be the newest night of `history`."""
    tests = report['tests']
    results = {t['key']: t['status'] for t in tests}
    links = link_behaviours(rows, tests)
    cover = coverage(rows, links, results)
    # The E2E runs the merged report comes from (test_report.py merge keeps them).
    e2e_runs = sorted({i.get('run_url') for i in report.get('inputs', [])
                       if any(s.startswith('e2e-') for s in i.get('sources', [])) and is_ci_url(i.get('run_url'))})
    nights = history['nights']
    if not nights or nights[0]['night'] != night:
        raise ValueError(f'{night} is not the newest night of the history')
    page_nights = list(reversed(nights[:PAGE_NIGHTS]))
    chars = series(history)
    behaviours_of: dict[str, list[str]] = {}
    for identifier, keys in links.items():
        for key in keys:
            behaviours_of.setdefault(key, []).append(identifier)

    passed = sum(t['status'] == 'passed' for t in tests)
    failed = sum(t['status'] == 'failed' for t in tests)
    skipped = sum(t['status'] == 'skipped' for t in tests)
    rate = pass_rate(passed, failed)
    previous = nights[1] if len(nights) > 1 else None
    previous_rate = night_rate(previous) if previous else None
    delta = delta_css = short_delta = ''
    if rate is not None and previous_rate is not None:
        diff = round(rate - previous_rate, 1)
        arrow = '▲' if diff > 0 else '▼' if diff < 0 else '±'
        delta = f'{arrow} {abs(diff):.1f} pt vs the night before'
        delta_css = 'good' if diff > 0 else 'bad' if diff < 0 else 'flat'
        short_delta = f'{arrow}{abs(diff):.1f} pt'
    failing = [t for t in tests if t['status'] == 'failed']
    # New: not failed the night before (passed, skipped, absent or never seen).
    new_failures = [t for t in failing if chars.get(t['key'], 'F')[1:2] != 'F']
    new_keys = {t['key'] for t in new_failures}
    recovered = [t for t in tests if t['status'] == 'passed' and chars.get(t['key'], '')[1:2] == 'F']
    flaky = sorted(((flips(chars.get(t['key'], '')), t) for t in tests
                    if flips(chars.get(t['key'], '')) >= 2), key=lambda p: (-p[0], p[1]['key']))
    # red at least the smallest chronic threshold, longest first (the tile counts them by threshold)
    chronic = sorted(((n, t) for n, t in ((streak(chars.get(t['key'], 'F')), t) for t in failing)
                      if n >= min(int(v) for v, _ in CHRONIC_VALUES)), key=lambda p: (-p[0], p[1]['key']))
    rate_css = '' if rate is None else 'good' if rate >= 99 else 'warn' if rate >= 95 else 'bad'
    verified = percent(cover['verified'], cover['total'])

    out: list[str] = []
    w = out.append
    w('<!doctype html><html lang="en"><head><meta charset="utf-8">'
      '<meta name="viewport" content="width=device-width,initial-scale=1">'
      f'<title>PonderIn tests · {esc(long_date(night))}</title><style>{stylesheet()}</style>'
      # The saved theme, before the page paints, as the example sets it: light or dark on data-theme, a named
      # theme on data-palette over its base (test_dashboard_board.js keeps the picker in step).
      f'<script>try{{var p=JSON.parse(localStorage.getItem({json.dumps(THEME_KEY)})),'
      f'b={json.dumps(THEME_BASES)},d=document.documentElement;'
      'if(p===\'light\'||p===\'dark\')d.dataset.theme=p;else if(b[p]){d.dataset.theme=b[p];d.dataset.palette=p}}'
      'catch(e){}</script></head><body><div class="wrap">')
    run = report.get('run_url')
    commit = report.get('commit', '')[:7]
    built = report.get('generated_at', '')[:16].replace('T', ' ')
    w('<header class="head"><div><p class="eyebrow">Nightly test health · PonderIn</p><h1>PonderIn</h1></div>'
      f'<div class="meta"><div>Night of <b>{esc(long_date(night))}</b></div>'
      + (f'<div>Run: <a href="{esc(run)}"><b>nightly CI</b></a></div>' if is_ci_url(run) else '')
      + (f'<div>Commit <b><code>{esc(commit)}</code></b></div>' if commit else '')
      + (f'<div>Built <b>{esc(built)} UTC</b></div>' if built else '')
      # Shown by the script: without JavaScript the page keeps the system's colours and the default layout.
      + '<div id="controls" class="controls" hidden>'
      '<button type="button" id="board-edit" class="ctl-link">Customise</button>'
      '<details class="settings"><summary>Display</summary><div class="settings-panel">'
      '<label for="theme-pick"><span class="lbl2">Theme</span></label><select id="theme-pick">'
      + ''.join(f'<optgroup label="{esc(group)}">'
                + ''.join(f'<option value="{esc(t)}"' + (f' data-base="{THEME_BASES[t]}"' if t in THEME_BASES else '')
                          + f'>{esc(label)}</option>' for t, label in themes) + '</optgroup>'
                for group, themes in THEME_GROUPS)
      + '</select></div></details></div></div></header>')
    missing = [t for t in tests if is_broken(t)]
    if missing:
        w(f'<p class="banner">⚠ {len(missing)} broken or incomplete run(s) tonight: '
          'the numbers of these levels are partial. See the Failures tab.</p>')
    # A suite retried once by tool/e2e/run.sh: green on its second attempt is flaky, not fixed.
    # A suite red on its second attempt too (a failed test or `runner failed`) is a failure, not flaky.
    red = {t['file'] for t in tests if t['status'] == 'failed'}
    retried = sorted({t['file'] for t in tests if t.get('retried')} - red)
    if retried:
        w(f'<p class="banner">⟳ {len(retried)} flaky suite(s) tonight, green only on a second attempt: '
          f'{esc(", ".join(retried))}. See the E2E run for the first attempt.</p>')

    blocks: dict[str, list[str]] = {}

    def block(name: str) -> Callable[[str], object]:
        """Starts the overview block `name` (BLOCKS); returns its writer."""
        blocks[name] = [f'<section class="block" data-block="{name}"><h2>{esc(BLOCKS[name])}</h2>']
        return blocks[name].append

    # Generic blocks: their card for some settings. The template the script clones for every block of a
    # type (`full`) holds every variant, those the settings do not choose hidden; a card of the default
    # layout, as read without JavaScript, only those they choose.
    cards: dict[str, Callable[[dict[str, str], bool], str]] = {}

    def part(kind: str, tag: str, values: dict[str, str], opts: dict[str, str], full: bool, html: str) -> str:
        attrs = shows(kind, values, opts)
        if not full and attrs.endswith(' hidden'):
            return ''
        name = tag.split(' ')[0]
        return f'<{tag}{attrs}>{html}</{name}>'

    def title(kind: str, opts: dict[str, str], full: bool, extra: str = '') -> str:
        return (f'<section class="block" data-block="{kind}" data-name="{esc(BLOCKS[kind])}"><h2>'
                + ''.join(part(kind, 'span', {name: value}, opts, full, esc(text))
                          for name, values in BLOCK_TITLES[kind].items() for value, text in values) + extra + '</h2>')

    def number_card(opts: dict[str, str], full: bool) -> str:
        def one(metric: str, html: str, **more: str) -> str:
            return part('number', 'div class="tile-slot"', {'metric': 'all ' + metric, **more}, opts, full, html)
        out = [title('number', opts, full), '<div class="tiles">',
               one('rate', tile('Pass rate', esc(show_percent(rate)), esc(delta), rate_css)),
               one('passed', tile('Passed', str(passed), f'{len(recovered)} recovered')),
               one('failed', tile('Failed', str(failed), f'{len(new_failures)} new', 'bad' if failed else '')),
               one('skipped', tile('Skipped', str(skipped),
                                   esc(show_percent(percent(skipped, len(tests)))) + ' of the tests'))]
        for value, _ in OPTIONS['number']['flips']['values']:
            out.append(one('flaky', tile('Flaky', str(sum(1 for n, _ in flaky if n >= int(value))),
                                         f'≥ {value} flips over {FLAKY_WINDOW} nights'), flips=value))
        for value, _ in OPTIONS['number']['chronic']['values']:
            red = sum(1 for n, _ in chronic if n >= int(value))
            out.append(one('chronic', tile('Chronic', str(red), f'red ≥ {value} nights',
                                           'bad' if red else ''), chronic=value))
        out.append(one('verified', tile('Behaviours verified', f'{cover["verified"]}/{cover["total"]}',
                                        esc(show_percent(verified)))))
        out.append(one('high', tile('High risk, no test', str(cover['high_untested']),
                                    f'CI ceiling: {ceiling}' if ceiling is not None else '',
                                    'bad' if cover['high_untested'] else 'good')))
        out.append('</div></section>')
        return ''.join(out)
    cards['number'] = number_card

    def filtered_rate(night: dict, which: str) -> float | None:
        levels = [l for l in night['levels'] if which in ('all', l['level'], l['platform'])]
        return pass_rate(sum(int(l['passed']) for l in levels), sum(int(l['failed']) for l in levels))

    # Every chart, drawn once: the cards of every chart block share them.
    charts = []
    for value, label in OPTIONS['chart']['period']['values']:
        shown_nights = page_nights[-int(value):]
        for which, name in OPTIONS['chart']['filter']['values']:
            charts.append(({'metric': 'rate', 'filter': which, 'period': value}, svg_line(
                [(n['night'], filtered_rate(n, which)) for n in shown_nights], 560, 200,
                f'pass rate per night, {name[0].lower() + name[1:]}, {label}')))
        charts.append(({'metric': 'verified', 'period': value}, svg_line(
            [(n['night'], percent(n['coverage']['verified'], n['coverage']['total']))
             for n in shown_nights if n.get('coverage')], 560, 200, f'behaviours verified per night, {label}')))

    def chart_card(opts: dict[str, str], full: bool) -> str:
        suffix = ''.join(part('chart', 'span', {'metric': 'rate', 'filter': which}, opts, full,
                              ' · ' + esc(name.split(': ')[1]))
                         for which, name in OPTIONS['chart']['filter']['values'] if which != 'all')
        return (title('chart', opts, full, suffix)
                + ''.join(part('chart', 'div', values, opts, full, svg) for values, svg in charts) + '</section>')
    cards['chart'] = chart_card

    # The table: a row per feature, risk, level and platform, level or platform; a column per level or
    # platform, each cell one measure, or a column per measure.
    catalogue = {r['id']: r for r in rows}
    row_words = {k: (label, words) for k, label, words in TABLE_ROWS}

    def row_keys(t: dict, dim: str) -> list:
        """The rows a test counts in: its features or risks (None: it proves no behaviour), or its level…"""
        if dim == 'pair':
            return [(t['level'], t['platform'])]
        if dim in ('level', 'platform'):
            return [t[dim]]
        return proven[dim][t['key']]
    proven = {dim: {t['key']: list(dict.fromkeys(catalogue[i][dim] for i in behaviours_of.get(t['key'], [])))
                    or [None] for t in tests} for dim in ('feature', 'risk')}

    def row_list(dim: str, unproven: bool) -> list[tuple[object, str]]:
        """The rows of a dimension (key, label as HTML), the row of tests that prove nothing if `unproven`."""
        if dim == 'pair':
            return [((l['level'], l['platform']), level_name(l)) for l in report['levels']]
        if dim == 'level':
            return [(k, esc(LEVEL_NAMES.get(k, k))) for k in dict.fromkeys(l[dim] for l in report['levels'])]
        if dim == 'platform':   # in the order of the columns by platform
            return [(k, esc(platform_label(k))) for k in platform_order(platforms, False)]
        if dim == 'feature':
            out = [(f['name'], esc(f['name'])) for f in cover['features']]
        else:
            risks = sorted(dict.fromkeys(r['risk'] for r in rows), key=lambda k: RISK_ORDER.get(k, len(RISK_ORDER)))
            out = [(k, esc(f'{RISKS[k].capitalize() if k in RISKS else k} risk')) for k in risks]
        if unproven and any(row_keys(t, dim) == [None] for t in tests):
            out.append((None, 'No behaviour'))
        return out

    by_key = {t['key']: t for t in tests}
    ran = {r['id']: [by_key[k] for k in links.get(r['id'], []) if results.get(k) in ('passed', 'failed')]
           for r in rows}

    platforms = {l['platform'] for l in report['levels']}

    # Each behaviour's lowest level of the pyramid among its tests that ran tonight: the only level it counts in,
    # by behaviour (Thomas's rule: a test higher up revalidates, and a revalidation counts in no measure).
    pyramid = [k for k, _ in MATRIX_LEVELS]
    lowest = {b['id']: min(levels, key=pyramid.index) if levels else None
              for b in rows for levels in [{t['level'] for t in ran[b['id']] if t['level'] in pyramid}]}

    # the tests of each (row, column) of a table, counted once for all its measures
    grouped: dict[tuple, dict] = {}
    any_column, total_row = object(), object()

    def cell_tests(r: str, c: str, keys: list[str]) -> dict:
        if (r, c, tuple(keys)) not in grouped:
            out: dict = {}
            for t in tests:
                columns = ([t[c]] if t[c] in keys else []) + [any_column] * (t[c] in keys)
                for row in row_keys(t, r) + [total_row]:
                    for col in columns:
                        out.setdefault((row, col), []).append(t)
            grouped[(r, c, tuple(keys))] = out
        return grouped[(r, c, tuple(keys))]

    def counts(chosen: list[dict]) -> dict:
        return {'tests': len(chosen), 'passed': sum(t['status'] == 'passed' for t in chosen),
                'failed': sum(t['status'] == 'failed' for t in chosen),
                'duration_ms': sum(int(t.get('duration_ms') or 0) for t in chosen)}

    def measure_cell(measure: str, c: dict) -> str:
        if measure == 'tests':
            return f'<td class="num">{c["tests"]}</td>'
        if measure == 'failed':
            return f'<td class="num{" bad-text" if c["failed"] else ""}">{c["failed"]}</td>'
        if measure == 'rate':
            return f'<td class="num">{esc(show_percent(pass_rate(c["passed"], c["failed"])))}</td>'
        return f'<td class="num">{esc(show_duration(c["duration_ms"]))}</td>'

    def table_title(r: str, c: str, m: str) -> str:
        if c == 'measures':
            return 'Pyramid' if r == 'pair' else f'Measures by {row_words[r][1]}'
        column = 'level' if c == 'level' else 'platform'
        if r == c:
            return f'{dict(TABLE_TITLES)[m]} by {column}'
        if r == 'pair':
            return f'{dict(TABLE_TITLES)[m]} by level and platform, then by {column}'
        return f'{dict(TABLE_TITLES)[m]} by {row_words[r][1]} and {column}'

    def stacked_table(r: str) -> str:
        """Rows × behaviours by level: one bar per row, each behaviour in the lowest level that tests it."""
        keys = [k for k, _ in MATRIX_LEVELS]
        names = dict(MATRIX_LEVELS)
        legend = ''.join(f'<span class="key"><span class="swatch lv-{k}"></span>{esc(label)}</span>'
                         for k, label in MATRIX_LEVELS)
        out = [f'<p class="stack-legend">{legend}</p>'
               f'<div class="scroll" tabindex="0" role="region" aria-label="{esc(table_title(r, "level", "behaviours"))}">'
               f'<table class="matrix stacked"><thead><tr><th>{esc(row_words[r][0])}</th>'
               '<th>Behaviours tested, by lowest level</th><th class="num">All levels</th></tr></thead><tbody>']

        def line(head: str, row_key, total: bool) -> str:
            members = [b for b in rows if total or r not in ('feature', 'risk') or b[r] == row_key]
            counted = dict.fromkeys(keys, 0)
            for b in members:
                level = lowest[b['id']]
                # by level, platform or pair, a row counts the behaviour only through a test at its lowest level:
                # a test higher up revalidates and counts nowhere (Thomas's rule)
                if level and (total or r in ('feature', 'risk') or any(
                        t['level'] == level and row_key in row_keys(t, r) for t in ran.get(b['id'], []))):
                    counted[level] += 1
            whole = len(members)
            segments = ''.join(
                f'<span class="seg lv-{k}" data-level="{k}" data-count="{n}" style="width:{100 * n / whole:.1f}%" '
                f'title="{esc(names[k])}: {n} / {whole}"></span>' for k, n in counted.items() if n)
            said = ', '.join(f'{names[k]} {n}' for k, n in counted.items() if n) or 'none'
            plural = 's' if whole != 1 else ''
            shown = ' · '.join(f'{names[k]} {n}' for k, n in counted.items() if n)
            mark = ' class="total"' if total else ''
            return (f'<tr{mark}><th scope="row">{head}</th><td class="bar"><span class="stack" role="img" '
                    f'aria-label="{esc(f"{said}, of {whole} behaviour{plural}")}">{segments}</span>'
                    + (f'<span class="muted small stack-counts" aria-hidden="true">{esc(shown)}</span>' if shown else '')
                    + '</td>' + matrix_cell(sum(counted.values()), whole, False) + '</tr>')
        for key, label in row_list(r, False):
            out.append(line(label, key, False))
        out.append(line('Total', None, True) + '</tbody></table></div>')
        return ''.join(out)

    def dimension_table(r: str, c: str, m: str) -> str:
        """Rows × levels or platforms, each cell measure `m`, a column for all of them and a total row."""
        if c == 'level' and m == 'behaviours':
            return stacked_table(r)
        if c == 'level':
            # every level, named as in the rows and the Pyramid (by behaviour: stacked_table)
            columns = [(k, LEVEL_NAMES.get(k, k)) for k in test_report.LEVELS]
            every = 'All levels'
        else:
            columns, every = [(k, platform_label(k)) for k in platform_order(platforms, True)], 'All platforms'
        keys = [k for k, _ in columns]
        sub = '<br><span class="muted small">by behaviour</span>' if m == 'behaviours' else ''
        out = [f'<div class="scroll" tabindex="0" role="region" aria-label="{esc(table_title(r, c, m))}">'
               f'<table class="matrix"><thead><tr><th>{esc(row_words[r][0])}</th>'
               + ''.join(f'<th class="num">{esc(label)}{sub}</th>' for _, label in columns)
               + f'<th class="num">{esc(every)}{sub}</th></tr></thead><tbody>']

        def line(head: str, row_key, total: bool) -> str:
            cells = []
            members = [b for b in rows if total or r not in ('feature', 'risk') or b[r] == row_key]
            for col in keys + [None]:
                if m == 'behaviours':
                    def fits(t: dict, b: dict) -> bool:
                        in_col = t[c] in keys if col is None else t[c] == col
                        in_col = in_col and t['level'] == lowest[b['id']]   # a revalidation counts nowhere
                        return in_col and (total or r in ('feature', 'risk') or row_key in row_keys(t, r))
                    part_ = sum(any(fits(t, b) for t in ran.get(b['id'], [])) for b in members)
                    cells.append(matrix_cell(part_, len(members)))
                else:
                    chosen = cell_tests(r, c, keys).get((total_row if total else row_key, any_column if col is None else col), [])
                    cells.append(measure_cell(m, counts(chosen)))
            mark = ' class="total"' if total else ''
            return f'<tr{mark}><th scope="row">{head}</th>{"".join(cells)}</tr>'
        for key, label in row_list(r, m != 'behaviours'):
            out.append(line(label, key, False))
        out.append(line('Total', None, True) + '</tbody></table></div>')
        return ''.join(out)

    def measures_table(r: str) -> str:
        """Rows × tests, failures, rate, total and average time: the pyramid's table, by any rows; by level
        or platform the rate night after night, by feature or risk the behaviours tested tonight."""
        by_tests = r in ('pair', 'level', 'platform')
        heads = (['Tests', 'Failed', 'Rate', 'Total time', 'Average time'] if by_tests
                 else ['Behaviours tested', 'Tests', 'Failed', 'Rate', 'Total time', 'Average time'])
        out = [f'<div class="scroll" tabindex="0" role="region" aria-label="{esc(table_title(r, "measures", ""))}">'
               '<table><thead><tr>'
               f'<th>{esc("Level" if r == "pair" else row_words[r][0])}</th>'
               + ''.join(f'<th class="num">{h}</th>' for h in heads)
               + ('<th>Rate over time</th>' if by_tests else '') + '</tr></thead><tbody>']
        listed_rows = row_list(r, True)
        for key, label in listed_rows:
            if by_tests:
                same = [l for l in report['levels'] if row_key_of(l, r) == key]
                c = {k: sum(int(l[k]) for l in same) for k in ('tests', 'passed', 'failed', 'duration_ms')}
                points = []
                for n in page_nights:
                    night_same = [l for l in n['levels'] if row_key_of(l, r) == key]
                    points.append((n['night'], pass_rate(sum(int(l['passed']) for l in night_same),
                                                         sum(int(l['failed']) for l in night_same))
                                   if night_same else None))
                name = key[0] if r == 'pair' else key
                spark = f'<td class="spark">{svg_line(points, 160, 28, f"rate {name}", True)}</td>'
                first = ''
            else:
                chosen = [t for t in tests if key in row_keys(t, r)]
                c = counts(chosen)
                members = [b for b in rows if b[r] == key] if key is not None else []
                first = (matrix_cell(sum(bool(ran.get(b['id'], [])) for b in members), len(members))
                         if key is not None else '<td class="num">—</td>')
                spark = ''
            average = round(c['duration_ms'] / c['tests']) if c['tests'] else 0
            out.append(f'<tr><td>{label}</td>{first}<td class="num">{c["tests"]}</td>'
                       f'<td class="num{" bad-text" if c["failed"] else ""}">{c["failed"]}</td>'
                       f'<td class="num">{esc(show_percent(pass_rate(c["passed"], c["failed"])))}</td>'
                       f'<td class="num">{esc(show_duration(c["duration_ms"]))}</td>'
                       f'<td class="num">{esc(show_duration(average))}</td>{spark}</tr>')
        if not listed_rows:
            out.append(f'<tr><td colspan="{len(heads) + 2 - (not by_tests)}" class="muted">'
                       'No test in this report.</td></tr>')
        out.append('</tbody></table></div>')
        return ''.join(out)

    drawn: dict[tuple, str] = {}

    def table_card(opts: dict[str, str], full: bool) -> str:
        variants = [({'rows': r, 'cols': 'measures'}, lambda r=r: measures_table(r)) for r, _, _ in TABLE_ROWS]
        variants += [({'rows': r, 'cols': c, 'measure': m}, lambda r=r, c=c, m=m: dimension_table(r, c, m))
                     for r, _, _ in TABLE_ROWS for c in ('level', 'platform') for m, _ in TABLE_MEASURES]
        out = [f'<section class="block" data-block="table" data-name="{esc(BLOCKS["table"])}"><h2>']
        out += [part('table', 'span', values, opts, full,
                     esc(table_title(values['rows'], values['cols'], values.get('measure', ''))))
                for values, _ in variants]
        out.append('</h2>')
        for values, make in variants:
            if full or not shows('table', values, opts).endswith(' hidden'):
                key = tuple(values.items())
                if key not in drawn:   # the default cards and the template share their tables
                    drawn[key] = make()
                out.append(part('table', 'div', values, opts, full, drawn[key]))
        notes = [({'cols': 'measures'}, PYRAMID_NOTE), ({'cols': 'level platform', 'measure': 'tests failed rate duration'},
                                                         PYRAMID_NOTE),
                 ({'cols': 'level', 'measure': 'behaviours'}, BEHAVIOURS_NOTE),
                 ({'cols': 'platform', 'measure': 'behaviours'}, PLATFORM_BEHAVIOURS_NOTE),
                 ({'cols': 'measures', 'rows': 'feature risk'}, TESTED_NOTE),
                 ({'cols': 'measures', 'rows': 'feature risk'}, PROVEN_ROWS_NOTE),
                 ({'cols': 'level platform', 'measure': 'tests failed rate duration', 'rows': 'feature risk'},
                  PROVEN_NOTE),
                 ({'cols': 'level platform', 'measure': 'behaviours', 'rows': 'pair level platform'}, BY_TEST_NOTE)]
        out += [part('table', 'p class="muted small"', values, opts, full, text) for values, text in notes]
        out.append('</section>')
        return ''.join(out)
    cards['table'] = table_card

    w = block('features')
    w('<div class="scroll"><table><thead><tr>'
      '<th>Feature</th><th class="num">Behaviours</th><th class="num">With a test</th>'
      '<th class="num">Verified</th><th class="num">Verified rate</th><th>High risk, no test</th>'
      '<th>Failing tonight</th></tr></thead><tbody>')
    for feature in cover['features']:
        high = ', '.join(feature['high_untested'])
        fail = ', '.join(feature['failing'])
        w(f'<tr><td>{esc(feature["name"])}</td><td class="num">{feature["total"]}</td>'
          f'<td class="num">{feature["tested"]}</td><td class="num">{feature["verified"]}</td>'
          f'<td class="num">{esc(show_percent(percent(feature["verified"], feature["total"])))}</td>'
          f'<td>{flag("⛔", high)}</td><td>{flag("✖", fail)}</td></tr>')
    w(f'<tr class="total"><td>Total</td><td class="num">{cover["total"]}</td><td class="num">{cover["tested"]}</td>'
      f'<td class="num">{cover["verified"]}</td><td class="num">{esc(show_percent(verified))}</td>'
      f'<td>{cover["high_untested"]}{f" (CI ceiling {ceiling})" if ceiling is not None else ""}</td><td></td></tr>')
    w('</tbody></table></div><p class="muted small">From <code>docs/tests/behaviours.md</code>: “with a test” = ✅, 🟡 '
      'or 🐞; “verified” = ✅. The ceiling is that of <code>tool/check-behaviours.ps1</code>.</p></section>')

    # The lists: each source's items, in order (HTML, and the `atleast` settings they count for). The
    # failure signatures are also the groups of the Failures tab, in the same order.
    groups: dict[str, list[dict]] = {}
    for t in failing:
        groups.setdefault(signature(t.get('message', '')), []).append(t)
    top = sorted(groups.items(), key=lambda g: (-len(g[1]), g[0]))

    def named(t: dict) -> str:
        return f'{esc(t["name"])} <span class="muted">{esc(t["file"])}</span>'
    sources = {
        # the new failures and recovered tests once, each shown for its own source and for both together
        'changes new': [(f'<span class="flag">✖ new</span> {named(t)}', {}) for t in new_failures],
        'changes recovered': [(f'<span class="ok-text">✔ recovered</span> {named(t)}', {}) for t in recovered],
        'flaky': [(f'{band(chars.get(t["key"], ""))} {esc(t["name"])} <span class="muted">· {count} flips · '
                   f'{"flaky" if count >= 3 else "maybe flaky"}</span>', {'flips': count}) for count, t in flaky],
        'chronic': [(f'{band(chars.get(t["key"], ""))} {named(t)} <span class="muted">· red for {n} nights</span>',
                     {'nights': n}) for n, t in chronic],
        'errors': [(f'<strong>×{len(members)}</strong> <span class="sig">{esc(sig)}</span> <span class="muted">· '
                    + esc(', '.join(sorted({LEVEL_NAMES.get(t['level'], t['level']) for t in members}))) + '</span>', {})
                   for sig, members in top],
    }
    # the note when the settings leave nothing: by source, and by threshold where the source has one
    notes = [({'source': k}, text) for k, _, _, text in LIST_SOURCES if text]
    notes += [({'source': 'flaky', 'flips': v}, f'No test flipped at least {v} times over the last {FLAKY_WINDOW} '
               'nights.') for v, _ in OPTIONS['list']['flips']['values']]
    notes += [({'source': 'chronic', 'nights': v}, f'No test has been red for at least {v} nights.')
              for v, _ in CHRONIC_VALUES]

    def list_card(opts: dict[str, str], full: bool) -> str:
        items = [(k, html, at) for k, more in sources.items() for html, at in more]
        hidden, empty = decide('list', [{'show': {'source': k}, 'atleast': at, 'items': ['count']}
                                        for k, _, at in items], opts)
        out = [title('list', opts, full)]
        # a list per source, the new failures and recovered tests in one (shown for any of their sources)
        for group in (('changes new', 'changes recovered'), ('flaky',), ('chronic',), ('errors',)):
            lis = ''.join(
                f'<li data-show-source="{k}" data-item-count'
                + ''.join(f' data-atleast-{n}="{v}"' for n, v in at.items()) + (' hidden' if gone else '') + f'>{html}</li>'
                for (k, html, at), gone in zip(items, hidden) if k in group and (full or not gone))
            shown = ' '.join(dict.fromkeys(' '.join(group).split(' ')))
            out.append(part('list', 'ul class="list"', {'source': shown}, opts, full, lis))
        out.append(f'<p class="muted" data-none="count"{"" if empty["count"] else " hidden"}>'
                   + ''.join(part('list', 'span', values, opts, full, esc(text)) for values, text in notes) + '</p>')
        out.append('</section>')
        return ''.join(out)
    cards['list'] = list_card

    w = out.append
    # ---- the KPI row, above the tabs (the example's markup)
    shown_rate = rate if rate is not None else 0
    red = sum(1 for n, _ in chronic if n >= CHRONIC_NIGHTS)
    w('<section class="kpis" id="kpis">'
      + kpi('ratio', 'Pass rate', esc(show_percent(rate)),
            f'{passed} / {passed + failed}'
            + (f' <span class="delta {delta_css}" title="vs the night before">{esc(short_delta)}</span>'
               if delta else ''),
            {'good': 'pass', 'warn': 'warn', 'bad': 'fail'}.get(rate_css, 'idle'),
            f'<div class="ratiobar"><span class="{rate_css}" style="width:{shown_rate:g}%"></span></div>')
      + kpi('passed', 'Passed', str(passed), f'{len(recovered)} recovered', 'pass')
      + kpi('failed', 'Failed', str(failed), f'{len(new_failures)} new', 'fail' if failed else 'idle')
      + kpi('skipped', 'Skipped', str(skipped), esc(show_percent(percent(skipped, len(tests)))) + ' of the tests')
      + kpi('chronic', 'Chronic', str(red), f'red {CHRONIC_NIGHTS}+ nights in a row',
            'crit' if red else 'idle')
      + kpi('verified', 'Behaviours verified', f'{cover["verified"]}/{cover["total"]}',
            esc(show_percent(verified)) + ' of the catalogue', 'pass' if cover['verified'] else 'idle')
      + kpi('high', 'High risk, no test', str(cover['high_untested']),
            f'CI ceiling: {ceiling}' if ceiling is not None else '', 'fail' if cover['high_untested'] else 'pass')
      + '</section>')

    first_tab = ' class="first"'
    tabs = [('overview', 'Overview', ''), ('failures', 'Failures', str(failed)),
            ('behaviours', 'Behaviours', ''), ('archive', 'Archive', str(len(nights)))]
    w('<div class="tabwrap">'
      + ''.join(f'<input type="radio" name="tab" id="tab-{k}"{" checked" if i == 0 else ""}>'
                for i, (k, _, _) in enumerate(tabs))
      + '<nav class="tabbar">'
      + ''.join(f'<label for="tab-{k}"{first_tab if i == 0 else ""}>{esc(label)}'
                + (f' <span class="cnt">· {cnt}</span>' if cnt else '') + '</label>'
                for i, (k, label, cnt) in enumerate(tabs))
      + (f'<a class="ext" href="{esc(run)}">CI run ↗</a>' if is_ci_url(run) else '')
      + '</nav>')

    w('<div class="tabpanel" id="panel-overview">')
    w(board(blocks, cards))
    w('</div>')

    # ---- failures, grouped by signature
    w('<div class="tabpanel" id="panel-failures">')
    if not top:
        w('<p class="muted">No failure tonight.</p>')
    for sig, members in top:   # the groups of the errors block
        scope = sorted({f'{LEVEL_NAMES.get(t["level"], t["level"])} · {PLATFORM_NAMES.get(t["platform"], t["platform"])}' for t in members})
        since = max(streak(chars.get(t['key'], 'F')) for t in members)
        ids = sorted({i for t in members for i in behaviours_of.get(t['key'], [])})
        w(f'<details class="failure"><summary><span class="count">×{len(members)}</span> '
          f'<span class="sig">{esc(sig)}</span><span class="muted"> · {esc(", ".join(scope))}'
          f' · red for {since} night{"s" if since != 1 else ""}' + (f' · behaviours {esc(", ".join(ids))}' if ids else '')
          + '</span></summary>')
        shown = shown_message(members[0])
        if shown:
            w(f'<pre>{esc(shown)}</pre>')
        elif members[0].get('level') == 'e2e':
            where = ', '.join(ci_link(url, 'E2E run') for url in e2e_runs) or 'tonight’s E2E run'
            w(f'<p class="muted small">E2E message not published: see the reports of {where} '
              '(kept 7 days).</p>')
        w('<ul class="list">')
        for t in members:
            tags = []
            if t['key'] in new_keys:
                tags.append('new')
            if flips(chars.get(t['key'], '')) >= 3:
                tags.append('flaky')
            n = streak(chars.get(t['key'], 'F'))
            if n > 1:
                tags.append(f'{n} nights')
            w(f'<li id="{anchor(t["key"])}">{band(chars.get(t["key"], "F"))} <strong>{esc(t["name"])}</strong> '
              f'<span class="muted">{esc(t["file"])}{" · " + esc(", ".join(tags)) if tags else ""}</span>'
              f'<code class="cmd">{esc(rerun(t))}</code></li>')
        w('</ul></details>')
    w('</div>')

    # ---- behaviours
    w('<div class="tabpanel" id="panel-behaviours"><p class="muted small">Every behaviour of the catalogue, '
      'its risk, its status, and tonight’s result of the tests its proofs cite.</p>')
    for feature in cover['features']:
        w(f'<details><summary><strong>{esc(feature["name"])}</strong> <span class="muted">· {feature["verified"]}/{feature["total"]} verified'
          + (f' · <span class="bad-text">{len(feature["high_untested"])} high risk, no test</span>' if feature['high_untested'] else '')
          + '</span></summary><div class="scroll"><table><thead><tr><th>Id</th><th>Behaviour</th><th>Risk</th>'
          '<th>Status</th><th>Linked tests tonight</th></tr></thead><tbody>')
        for row in feature['rows']:
            linked = links.get(row['id'], [])
            states = [results.get(k) for k in linked]
            if row['proofs'] and all(file == ACCEPTANCE_PROOF for file, _ in row['proofs']):
                tonight = '<span class="muted">phone acceptance sheet</span>'
            elif not linked:
                tonight = '<span class="muted">—</span>'
            elif 'failed' in states:
                tonight = f'<span class="flag">✖ {states.count("failed")} failed / {len(linked)}</span>'
            else:
                tonight = f'<span class="ok-text">✔ {len(linked)}</span>'
            risky = row['risk'] == 'H' and row['status'] == '❌'
            row_class = ' class="risk"' if risky else ''
            w(f'<tr{row_class}><td><code>{esc(row["id"])}</code></td>'
              f'<td>{esc(row["text"])}</td><td>{esc(RISKS.get(row["risk"], row["risk"]))}</td>'
              f'<td>{esc(row["status"])} {esc(STATUSES.get(row["status"], "unknown"))}</td><td>{tonight}</td></tr>')
        w('</tbody></table></div></details>')
    w('</div>')

    # ---- archive
    w('<div class="tabpanel" id="panel-archive"><div class="scroll"><table><thead><tr><th>Night</th>'
      '<th class="num">Rate</th><th class="num">Passed</th><th class="num">Failed</th>'
      '<th class="num">Skipped</th><th class="num">Verified</th><th>Run</th></tr></thead><tbody>')
    for n in nights:
        p, f, s = night_totals(n)
        c = n.get('coverage') or {}
        w(f'<tr><td>{esc(long_date(n["night"]))}</td><td class="num">{esc(show_percent(night_rate(n)))}</td>'
          f'<td class="num">{p}</td><td class="num">{f}</td><td class="num">{s}</td>'
          f'<td class="num">{esc(c.get("verified", "—"))}/{esc(c.get("total", "—"))}</td>'
          f'<td>{ci_link(n.get("run"), "CI")}</td></tr>')
    w('</tbody></table></div></div></div>')
    w('<footer class="muted small">Built by <code>tool/test_dashboard.py</code> · '
      'plans: <code>docs/plans/2026-12-04-test-dashboard.md</code>, '
      '<code>docs/plans/2026-12-05-dashboard-widgets.md</code>, '
      '<code>docs/plans/2026-12-05-dashboard-generic-widgets.md</code>, '
      '<code>docs/plans/2026-12-05-dashboard-example-look.md</code></footer></div></body></html>')
    return ''.join(out)


CSS = """
body{font-size:14px}
a,.eyebrow,.controls select,.settings>summary,.ctl-link{color:var(--link)}
.controls select,.settings>summary,.ctl-link{border-color:var(--link)}
.head .meta,.kpi .lbl,.tabbar label,.tabbar a,.tabbar .cnt{color:var(--ink2)}.tabbar .cnt{opacity:1}
#tab-overview:checked~.tabbar label[for="tab-overview"],#tab-failures:checked~.tabbar label[for="tab-failures"],
#tab-archive:checked~.tabbar label[for="tab-archive"],#tab-behaviours:checked~.tabbar label[for="tab-behaviours"]{
background:var(--link);border-color:var(--link);color:var(--surface)}
#tab-overview:checked~.tabbar label .cnt,#tab-failures:checked~.tabbar label .cnt,
#tab-archive:checked~.tabbar label .cnt,#tab-behaviours:checked~.tabbar label .cnt{color:inherit}
.matrix tbody th{text-transform:none;letter-spacing:0;text-align:left;white-space:normal}
table.matrix td.num,table.matrix th.num{text-align:right}
.matrix thead th:first-child{text-align:left}th .small{font-size:11px;font-weight:500;text-transform:none;letter-spacing:0}
.muted{color:var(--ink2)}.small{font-size:13px}
.banner{background:var(--risk);border-radius:8px;padding:10px 14px;margin:0 0 22px}
.controls[hidden]{display:none}details.settings{border:0;padding:0}.settings>summary::after{content:" ▾"}
.kpi .sub{color:var(--ink2)}.delta.good{color:var(--good-ink)}.delta.bad{color:var(--bad-ink)}
.ratiobar span.bad{background:var(--fail)}
.tiles{display:grid;grid-template-columns:repeat(auto-fit,minmax(128px,1fr));gap:12px;margin:20px 0}
.tile{background:var(--surface);border:1px solid var(--ring);border-radius:10px;padding:12px 14px}
.tile-label{margin:0;color:var(--ink2);font-size:13px}.tile-value{margin:2px 0;font-size:26px;font-weight:600}
.tile-detail{margin:0;color:var(--ink2);font-size:12px;min-height:1em}
.tile.good{border-top:4px solid var(--good)}.tile.warn{border-top:4px solid var(--warn)}
.tile.bad{border-top:4px solid var(--bad)}
#tab-behaviours:checked~#panel-behaviours{display:block}
#tab-behaviours:focus-visible~.tabbar label[for=tab-behaviours]{outline:2px solid var(--accent);outline-offset:2px}
#panel-failures,#panel-behaviours,#panel-archive,#board .block{background:var(--surface);border:1px solid var(--hair);
border-radius:12px;padding:20px 22px;min-width:0}
#board .block h2,.tabpanel h2{font-size:14px;text-transform:uppercase;letter-spacing:.07em;margin:0 0 12px}
select,button,input{font:inherit;color:var(--ink);background:var(--surface);border:1px solid var(--grid);
border-radius:6px;padding:4px 8px}button{cursor:pointer}button:disabled{opacity:.4;cursor:default}
::placeholder{color:var(--ink2);opacity:1}
.sr-only{position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0 0 0 0);white-space:nowrap}
button.on,button[aria-pressed="true"]{border-color:var(--series);color:var(--link);font-weight:600}
#board{display:flex;flex-direction:column;gap:16px}
.board-row{position:relative;display:grid;grid-template-columns:repeat(6,minmax(0,1fr));gap:16px}
.slot{min-width:0}.block{min-width:0}
.w-third{grid-column:var(--c,auto)/span 2}.w-half{grid-column:var(--c,auto)/span 3}
.w-two{grid-column:var(--c,auto)/span 4}.w-full{grid-column:1/-1}
@media (max-width:800px){.board-row{grid-template-columns:minmax(0,1fr)}.slot{grid-column:1/-1}
[data-nudge],.bbar .bwidths,.drop-ghost{display:none}}
#board.editing .slot{outline:1px dashed var(--axis);outline-offset:4px;border-radius:6px}
.bbar{display:flex;gap:4px;align-items:center;flex-wrap:wrap;margin-bottom:8px;padding:4px;
background:var(--page);border-radius:6px}
.bbar input{flex:1 1 120px;min-width:0}.bbar button{padding:2px 7px}.bwidths{display:inline-flex;gap:2px}
.grip{color:var(--ink2);padding:0 4px;cursor:grab}.dragging{opacity:.4}
.spacer-edit{min-height:72px;border:1px dashed var(--axis);border-radius:6px;display:grid;place-items:center;
color:var(--ink2)}.spacer-gap{min-height:1px}
.row-gap{border:1px dashed var(--grid);border-radius:6px;padding:2px;text-align:center;font-size:12px;
color:var(--ink2)}
.drop-gap{border-color:var(--series);color:var(--link)}.drop-into{outline:1px dashed var(--series)}
.drop-before{box-shadow:-4px 0 0 var(--series)}.drop-after{box-shadow:4px 0 0 var(--series)}
.drop-ghost{position:absolute;top:0;bottom:0;border:2px dashed var(--series);border-radius:6px;pointer-events:none}
.addbar{display:flex;gap:8px;align-items:center;flex-wrap:wrap}.addbar .reset{margin-left:auto}
.scroll{overflow-x:auto}table{border-collapse:collapse;width:100%}
th{color:var(--ink2)}td.num,th.num{text-align:right}
tr.total td{font-weight:600}tr.risk td{background:var(--risk)}
.flag,.bad-text{color:var(--bad-ink);font-weight:600}.ok-text{color:var(--good-ink)}
.tile-slot{display:contents}.tile-slot[hidden]{display:none}.list .sig{font-family:ui-monospace,monospace;font-size:13px}
.bopts{display:flex;gap:8px;flex-wrap:wrap;margin:-4px 0 8px;font-size:13px}.bopts select{padding:2px 4px}
.matrix .cell{white-space:nowrap}
.stacked td.bar{width:100%;min-width:180px;vertical-align:middle}.stacked tbody th{min-width:200px}.stacked td,.stacked th{vertical-align:middle}
.stack{display:flex;height:12px;border-radius:4px;overflow:hidden;background:var(--grid)}
.stack .seg{display:block;height:100%;min-width:4px;box-sizing:border-box;border-right:2px solid var(--surface)}
.stack .seg:last-child{border-right:0}@media (forced-colors:active){.stack .seg,.swatch{forced-color-adjust:none}.stack{outline:1px solid CanvasText}}
.stack-counts{display:block;margin-top:2px;text-align:left}.stack-legend{display:flex;flex-wrap:wrap;gap:4px 14px;margin:0 0 8px;font-size:13px}
.stack-legend .key{display:inline-flex;align-items:center;gap:6px}
.swatch{display:inline-block;width:10px;height:10px;border-radius:2px}
.lv-unit{background:var(--lv-unit)}.lv-widget{background:var(--lv-widget)}.lv-data{background:var(--lv-data)}.lv-flow{background:var(--lv-flow)}.lv-e2e{background:var(--lv-e2e)}.lv-golden{background:var(--lv-golden)}
.matrix thead th:first-child{position:sticky;left:0;background:var(--surface);z-index:1}
.matrix tbody th{position:sticky;left:0;z-index:1;background:var(--surface);
font-weight:400;color:var(--ink);font-size:inherit}.matrix tr.total th{font-weight:600}.meter{display:block;height:4px;margin-top:4px;border-radius:2px;
background:var(--grid)}.meter>span{display:block;height:100%;border-radius:2px;background:var(--series)}
.chart{width:100%;height:auto;display:block}.spark .chart{width:160px}
.chart .grid{stroke:var(--grid);stroke-width:1}.chart .tick{fill:var(--ink2);font-size:11px}
.chart .line{fill:none;stroke:var(--series);stroke-width:2}
.chart .dot{fill:var(--series);stroke:var(--surface);stroke-width:2}
.spark .chart .dot{stroke-width:0}.spark .chart .line{stroke-width:1.5}
.list{list-style:none;margin:0;padding:0}.list li{padding:6px 0;border-bottom:1px solid var(--grid)}
.band{display:inline-flex;gap:2px;vertical-align:middle}.pip{width:9px;height:9px;border-radius:2px;background:var(--grid)}
.pip.ok{background:var(--good)}.pip.ko{background:var(--bad)}.pip.skip{background:var(--axis)}
details{border-bottom:1px solid var(--grid);padding:8px 0}summary{cursor:pointer}
.failure .count{font-weight:700;margin-right:6px}.failure .sig{font-family:ui-monospace,monospace;font-size:13px}
pre{white-space:pre-wrap;background:var(--page);padding:10px;border-radius:6px;font-size:12px;max-height:240px;overflow:auto}
.cmd{display:block;margin-top:4px;color:var(--ink2);word-break:break-all}
footer{margin-top:24px}
"""


# ------------------------------------------------------------------ demo

def demo(folder: Path) -> None:
    """Invented tests and nights (recipe §5).

    Writes `history.json` (30 nights), `report.json` (the night after them,
    with a new failure and a recovered test) and `index.html` built from both,
    so every block of the page shows. Rerun `page --night 2026-12-05` on the
    first two to rebuild the page."""
    rng = random.Random(4)
    catalogue = read_catalogue(CATALOGUE)
    files = {'unit': 'test/unit/demo/schedule_test.dart', 'widget': 'test/widget/demo/home_test.dart',
             'data': 'test/integration/demo/store_test.dart', 'flow': 'test/flows/demo_flow_test.dart',
             'server': 'supabase/functions/_shared/demo_test.ts', 'e2e': 'patrol_test/demo_test.dart'}
    platform = {'server': 'deno', 'e2e': 'android'}
    proofs = [(f'test/{f}_test.dart', frag) for row in catalogue for f, frag in row['proofs']
              if proof_test_file(f) == f'test/{f}_test.dart'][:12]   # host tests
    tests = []
    for level, file in files.items():
        for i in range(12 if level in ('unit', 'widget') else 5):
            tests.append({'level': level, 'platform': platform.get(level, 'host'), 'file': file,
                          'name': f'demo {level} {i + 1}'})
    for file, fragment in proofs:   # some tests prove catalogue behaviours
        tests.append({'level': test_report.flutter_level(file), 'platform': 'host', 'file': file,
                      'name': f'{fragment} (demo)'})
    errors = ['Expected: <2>\n  Actual: <1>', 'TimeoutException after 0:00:30.000000',
              'Null check operator used on a null value']
    history = empty_history()
    start = datetime.date(2026, 11, 5)
    for day in range(DEMO_NIGHTS + 1):
        night = (start + datetime.timedelta(days=day)).isoformat()
        night_tests = []
        for i, base in enumerate(tests):
            status = 'passed'
            if i % 17 == 3 and rng.random() < 0.5:
                status = 'failed'          # flaky
            if i % 29 == 7 and day > 20:
                status = 'failed'          # broken for the last nights
            if i % 31 == 5:
                status = 'skipped'
            if day == DEMO_NIGHTS and i in (0, 7):
                status = 'failed' if i == 0 else 'passed'   # one new failure, one recovery
            test = test_report.make_test(base['level'], base['platform'], base['file'], base['name'],
                                         status, rng.randint(5, 900), errors[i % 3] + f' (id {i})')
            night_tests.append(test)
        report = test_report.report(test_report.unique_keys(night_tests), ["demo"])
        report['run_url'] = f'https://github.com/example/demo/actions/runs/{1000 + day}'
        links = link_behaviours(catalogue, night_tests)
        results = {t['key']: t['status'] for t in night_tests}
        cover = coverage(catalogue, links, results)
        if day < DEMO_NIGHTS:
            history = add_night(history, report, night, cover)
    folder.mkdir(parents=True, exist_ok=True)
    (folder / 'report.json').write_text(json.dumps(report, ensure_ascii=False, indent=1), encoding='utf-8')
    (folder / 'history.json').write_text(json.dumps(history, ensure_ascii=False), encoding='utf-8')
    shown = add_night(history, report, night, cover)
    (folder / 'index.html').write_text(build(report, shown, catalogue, read_ceiling(CHECK_SCRIPT), night),
                                       encoding='utf-8')


# ------------------------------------------------------------------- cli

def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    commands = parser.add_subparsers(dest='command', required=True)
    page = commands.add_parser('page')
    page.add_argument('--report', type=Path, required=True)
    page.add_argument('--history', type=Path, help='compact history, read then written back')
    page.add_argument('--night', help='YYYY-MM-DD; default: the report date (UTC)')
    page.add_argument('--catalogue', type=Path, default=CATALOGUE)
    page.add_argument('--check-script', type=Path, default=CHECK_SCRIPT)
    page.add_argument('-o', '--output', type=Path, required=True)
    sample = commands.add_parser('demo')
    sample.add_argument('-o', '--output', type=Path, required=True)
    args = parser.parse_args(argv)

    if args.command == 'demo':
        demo(args.output)
        return 0
    report = json.loads(args.report.read_text(encoding='utf-8'))
    if report.get('schema') != test_report.SCHEMA:
        raise SystemExit(f'{args.report}: unknown report schema {report.get("schema")!r}')
    night = args.night or (report.get('generated_at') or datetime.date.today().isoformat())[:10]
    night = datetime.date.fromisoformat(night).isoformat()   # one spelling, so nights sort as text
    rows = read_catalogue(args.catalogue)
    links = link_behaviours(rows, report['tests'])
    cover = coverage(rows, links, {t['key']: t['status'] for t in report['tests']})
    history = empty_history()
    if args.history and args.history.is_file():
        history = json.loads(args.history.read_text(encoding='utf-8'))
    newest = history.get('nights') and history['nights'][0]['night']
    if newest and night < newest:
        raise SystemExit(f'{night} is older than the newest recorded night {newest}: '
                         'the page only shows the newest night')
    history = add_night(history, report, night, cover)
    if args.history:
        args.history.parent.mkdir(parents=True, exist_ok=True)
        # Written aside then swapped in: a cancelled job never leaves half a history.
        partial = args.history.with_name(args.history.name + '.partial')
        partial.write_text(json.dumps(history, ensure_ascii=False), encoding='utf-8')
        os.replace(partial, args.history)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(build(report, history, rows, read_ceiling(args.check_script), night),
                           encoding='utf-8')
    print(f'{args.output}: {len(report["tests"])} tests, {len(history["nights"])} night(s)')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
