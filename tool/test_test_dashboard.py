"""Tests of tool/test_dashboard.py: catalogue, history, failures and the page."""
import html
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_dashboard as dash  # noqa: E402
import test_report  # noqa: E402

CATALOGUE = """# Behaviours

| ID | Behaviour | R | Status | Proof |
|---|---|---|---|---|
| NOT-01 | before any feature heading | M | ❌ |  |

## 1. Data: upgrade

| ID | Behaviour | R | Status | Proof |
|---|---|---|---|---|
| UPG-01 | Old database → the app opens | H | ✅ | `integration/database_upgrade#an old database opens` |
| UPG-02 | Settings kept | H | ❌ |  |
| UPG-03 | Lists kept | M | 🟡 (names only) | `integration/database_upgrade#keeps its lists`<br>`flows/relaunch_flow#a new list` |

## 2. Streak

| ID | Behaviour | R | Status | Proof |
|---|---|---|---|---|
| STRK-01 | Streak shown | L | 🐞 (lost offline) | `flows/relaunch_flow#a 4-day streak` |
| STRK-02 | Device | M | 📵 (acceptance test) |  |
"""


def test(name, file, status='passed', level='unit', platform='host', message=''):
    return test_report.make_test(level, platform, file, name, status, 10, message)


def report(tests):
    data = test_report.report(test_report.unique_keys(tests), ['flutter'])
    data['run_url'] = 'https://ci/run/1'
    data['generated_at'] = '2026-12-05T02:00:00Z'
    return data


class Catalogue(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.path = Path(folder.name) / 'behaviours.md'
        self.path.write_text(CATALOGUE, encoding='utf-8')
        self.rows = dash.read_catalogue(self.path)

    def test_rows_features_and_proofs(self):
        self.assertEqual([r['id'] for r in self.rows], ['NOT-01', 'UPG-01', 'UPG-02', 'UPG-03', 'STRK-01', 'STRK-02'])
        upg3 = self.rows[3]
        self.assertEqual((upg3['feature'], upg3['risk'], upg3['status'], upg3['note']),
                         ('Data: upgrade', 'M', '🟡', '(names only)'))
        self.assertEqual(upg3['proofs'], [('integration/database_upgrade', 'keeps its lists'),
                                          ('flows/relaunch_flow', 'a new list')])

    def test_links_follow_file_and_title_fragment(self):
        tests = [test('an old database opens at the current schema', 'test/integration/database_upgrade_test.dart'),
                 test('an upgraded database keeps its lists, names', 'test/integration/database_upgrade_test.dart', 'failed'),
                 test('a new list, its words', 'test/flows/relaunch_flow_test.dart'),
                 test('a new list, its words', 'test/unit/other_test.dart')]
        links = dash.link_behaviours(self.rows, tests)
        self.assertEqual(links['UPG-01'], ['test/integration/database_upgrade_test.dart|an old database opens at the current schema|host'])
        self.assertEqual(len(links['UPG-03']), 2)
        self.assertEqual(links['UPG-02'], [])
        cover = dash.coverage(self.rows, links, {t['key']: t['status'] for t in tests})
        self.assertEqual((cover['total'], cover['tested'], cover['verified'], cover['high_untested']), (6, 3, 1, 1))
        feature = cover['features'][1]
        self.assertEqual((feature['high_untested'], feature['failing']), (['UPG-02'], ['UPG-03']))

    def test_links_follow_the_proofs_made_on_a_device(self):
        # patrol_test/ is read as it is written, not under test/; a row of the acceptance sheet has no test
        rows = [{'id': 'REM-15', 'proofs': [('patrol_test/offline/reminders', 'the notification shows')]},
                {'id': 'VOICE-15', 'proofs': [('docs/tests/v1-acceptance', 'VOICE-15')]}]
        tests = [test('the notification shows on time', 'patrol_test/offline/reminders_test.dart', level='e2e',
                      platform='android'),
                 test('the notification shows on time', 'test/patrol_test/offline/reminders_test.dart'),
                 test('VOICE-15', 'test/docs/tests/v1-acceptance_test.dart')]
        links = dash.link_behaviours(rows, tests)
        self.assertEqual(links, {'REM-15': [tests[0]['key']], 'VOICE-15': []})

    def test_real_catalogue_and_ceiling(self):
        rows = dash.read_catalogue(dash.CATALOGUE)
        text = dash.CATALOGUE.read_text(encoding='utf-8')
        self.assertEqual(len(rows), len(re.findall(r'^\|\s*[A-Z]+-\d+\s*\|', text, re.M)))
        self.assertNotIn('?', {r['status'] for r in rows})
        self.assertTrue(all(r['feature'] for r in rows))
        ceiling = dash.read_ceiling(dash.CHECK_SCRIPT)
        self.assertIsInstance(ceiling, int)
        # check-behaviours.ps1 keeps the ceiling equal to the real count.
        self.assertEqual(ceiling, sum(r['risk'] == 'H' and r['status'] == '❌' for r in rows))


class History(unittest.TestCase):
    cover = {'total': 2, 'tested': 1, 'verified': 1, 'high_untested': 0}

    def test_nights_newest_first_replaced_and_compacted(self):
        history = dash.empty_history()
        first = report([test('a', 'f'), test('gone', 'f', 'failed')])
        history = dash.add_night(history, first, '2026-12-01', self.cover)
        second = report([test('a', 'f', 'failed'), test('new', 'f', 'skipped')])
        history = dash.add_night(history, second, '2026-12-02', self.cover)
        self.assertEqual([n['night'] for n in history['nights']], ['2026-12-02', '2026-12-01'])
        self.assertEqual(dash.series(history), {'f|a|host': 'FP', 'f|gone|host': '-F', 'f|new|host': 'S-'})
        again = report([test('a', 'f'), test('new', 'f')])
        history = dash.add_night(history, again, '2026-12-02', self.cover)
        self.assertEqual(len(history['nights']), 2)
        self.assertEqual(dash.series(history)['f|a|host'], 'PP')
        self.assertEqual(history['nights'][0]['coverage'], self.cover)
        self.assertEqual(history['nights'][0]['run'], 'https://ci/run/1')

    def test_old_nights_and_their_tests_leave(self):
        history = dash.empty_history()
        history = dash.add_night(history, report([test('old', 'f')]), '2025-01-01', self.cover)
        for day in range(dash.MAX_NIGHTS):
            night = f'2026-{1 + day // 28:02d}-{1 + day % 28:02d}' if day < 336 else f'2027-01-{day - 335:02d}'
            history = dash.add_night(history, report([test('a', 'f')]), night, self.cover)
        self.assertEqual(len(history['nights']), dash.MAX_NIGHTS)
        self.assertEqual([t['key'] for t in history['tests']], ['f|a|host'])

    def test_unknown_schema_is_refused(self):
        with self.assertRaises(SystemExit):
            dash.add_night({'schema': 9, 'tests': [], 'nights': []}, report([]), '2026-12-01', self.cover)

    def test_streak_and_flips(self):
        self.assertEqual(dash.streak('FFFP'), 3)
        self.assertEqual(dash.streak('PFF'), 0)
        self.assertEqual(dash.flips('PFPFSP'), 4)
        self.assertEqual(dash.flips('P' * 14 + 'FPFPFP'), 0)


class Failures(unittest.TestCase):
    def test_signature_drops_what_changes(self):
        self.assertEqual(dash.signature('Expected: <2>\n  Actual: <1>'), 'Expected: <<n>>')
        self.assertEqual(dash.signature('user a.b@x.io failed at /home/runner/work/x.dart:12:3'),
                         dash.signature('user c@y.com failed at /tmp/y.dart:9'))
        self.assertEqual(dash.signature('row deadbeefcafe9 missing'), 'row <id> missing')
        self.assertEqual(dash.signature('row 123e4567-e89b-12d3-a456-426614174000 missing'), 'row <id> missing')
        self.assertEqual(dash.signature('row 9F1C2B3A-AB12-4CDE-BF01-0A1B2C3D4E5F missing'), 'row <id> missing')
        self.assertEqual(dash.signature('took 12345678 ms'), dash.signature('took 1234567 ms'))
        self.assertEqual(dash.signature(''), '(no message)')

    def test_public_messages(self):
        # A JWT-shaped value, assembled so the secret scan does not read it as a key.
        token = '.'.join(('eyJ' + 'hbGciOiJIUzI1NiJ9', 'eyJ' + 'zdWIiOiIxIn0', 'c2lnbmF0dXJl'))
        text = f'GET https://abc.supabase.co/rest/v1/x?k=1 as e2e@ponderin.test with {token}'
        self.assertEqual(dash.scrub(text), 'GET <url> as <e-mail> with <token>')
        self.assertEqual(dash.shown_message(test('a', 'patrol_test/q_test.dart', 'failed', 'e2e', 'android',
                                                 'login e2e@ponderin.test refused')), '')
        self.assertIn('<url>', dash.signature('timeout on https://abc.supabase.co/auth'))
        self.assertEqual(dash.scrub("host 'abcdefghij.supabase.co' key sb_secret_x1Y2 Bearer abc.def"),
                         "host '<host>' key <token> Bearer <token>")

    def test_rerun_commands(self):
        self.assertEqual(dash.rerun(test('a "b"', 'test/unit/x_test.dart')),
                         "flutter test test/unit/x_test.dart --plain-name 'a \"b\"'")
        self.assertEqual(dash.rerun(test('$(rm -rf ~) #2', 'test/unit/x_test.dart')),
                         "flutter test test/unit/x_test.dart --plain-name '$(rm -rf ~)'")
        self.assertEqual(dash.rerun(test(test_report.NO_RESULTS, 'supabase/functions', level='server', platform='deno')),
                         'cd supabase/functions && deno test --config deno.json --frozen --allow-env')
        self.assertEqual(dash.rerun(test(test_report.RUNNER_FAILED, 'test/unit')), 'flutter test test/unit')
        self.assertIn('deno test --config deno.json --frozen', dash.rerun(test('a', 'supabase/functions/_shared/x_test.ts',
                                                   level='server', platform='deno')))
        self.assertEqual(dash.rerun(test('a', 'patrol_test/q_test.dart', level='e2e', platform='android')),
                         'patrol test --target patrol_test/q_test.dart '
                         '--dart-define-from-file=patrol_test/e2e.env.json -d <device-id>')

    def test_one_rounding(self):
        self.assertEqual(dash.show_percent(dash.pass_rate(2, 1)), '66.7%')
        self.assertEqual(dash.show_percent(dash.pass_rate(0, 0)), '—')
        self.assertEqual(dash.show_duration(65000), '65.0 s')
        self.assertEqual(dash.show_duration(125000), '2 min 05 s')


def stack(cells: str) -> dict[str, int]:
    """The segments of a stacked bar: level → behaviours, in their order."""
    return {k: int(n) for k, n in re.findall(r'data-level="([a-z0-9]+)" data-count="(\d+)"', cells)}


def list_card(page: str, source: str) -> str:
    """The list card of the default layout (the page read without JavaScript) whose source is `source`."""
    board = page[:page.index('<template id="block-')]
    card = board[board.index(f'<section class="block" data-block="list" data-name="List"><h2><span data-show-source="{source}">'):]
    return card[:card.index('</section>')]


class Page(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.dir = Path(folder.name)
        (self.dir / 'behaviours.md').write_text(CATALOGUE, encoding='utf-8')

    def page(self, tests, history=None, night='2026-12-05'):
        path = self.dir / 'report.json'
        path.write_text(json.dumps(report(tests)), encoding='utf-8')
        args = ['page', '--report', str(path), '--night', night, '--catalogue', str(self.dir / 'behaviours.md'),
                '-o', str(self.dir / 'index.html')]
        if history:
            args += ['--history', str(history)]
        self.assertEqual(dash.main(args), 0)
        return (self.dir / 'index.html').read_text(encoding='utf-8')

    def test_names_and_messages_are_escaped(self):
        page = self.page([test('<script>alert(1)</script>', 'test/unit/x_test.dart', 'failed',
                               message='<img src=x onerror=alert(1)>')])
        self.assertNotIn('<script>alert', page)
        self.assertNotIn('<img src=x', page)
        self.assertIn('&lt;script&gt;', page)

    def test_odd_levels_and_run_links_stay_inert(self):
        bad = test('a', 'test/unit/x_test.dart', level='<b>x</b>')
        data = report([bad])
        data['run_url'] = 'javascript:alert(1)'
        path = self.dir / 'odd.json'
        path.write_text(json.dumps(data), encoding='utf-8')
        dash.main(['page', '--report', str(path), '--night', '2026-12-05', '--catalogue',
                   str(self.dir / 'behaviours.md'), '-o', str(self.dir / 'odd.html')])
        page = (self.dir / 'odd.html').read_text(encoding='utf-8')
        self.assertNotIn('<b>x</b>', page)
        self.assertNotIn('javascript:', page)
        data['run_url'] = 'https://github.com/LampeB/PonderIn/actions/runs/1'
        path.write_text(json.dumps(data), encoding='utf-8')
        dash.main(['page', '--report', str(path), '--night', '2026-12-05', '--catalogue',
                   str(self.dir / 'behaviours.md'), '-o', str(self.dir / 'odd.html')])
        self.assertIn('href="https://github.com/LampeB/', (self.dir / 'odd.html').read_text(encoding='utf-8'))

    def test_blocks_and_a_broken_run_banner(self):
        page = self.page([test('an old database opens at the current schema', 'test/integration/database_upgrade_test.dart',
                               level='data'),
                          test(test_report.NO_RESULTS, 'supabase/functions', 'failed', 'server', 'deno', 'none')])
        for text in ('Pyramid', 'Coverage by feature', 'Flaky tests', 'Failures <span class="cnt">· 1</span>',
                     'Archive <span class="cnt">· 1</span>', 'Night of <b>5 December 2026</b>', 'broken or incomplete run(s)', 'UPG-02', 'Data <span class="muted">· host'):
            self.assertIn(text, page)

    def test_a_suite_green_on_its_retry_shows_as_flaky(self):
        e2e = 'patrol_test/quiz_test.dart'
        retried = test('a quiz', e2e, level='e2e', platform='android')
        retried['retried'] = 'Gradle build failed'
        page = self.page([retried, test('a', 'test/unit/x_test.dart')])
        self.assertIn('⟳ 1 flaky suite(s) tonight, green only on a second attempt: '
                      'patrol_test/quiz_test.dart.', page)
        # Red on its second attempt too: a failure, not a flaky suite, even
        # with green scenarios beside the runner's own failed entry.
        crashed = test(test_report.RUNNER_FAILED, e2e, 'failed', 'e2e', 'android')
        crashed['retried'] = 'Gradle build failed'
        self.assertNotIn('flaky suite(s) tonight', self.page([retried, crashed]))
        retried['status'] = 'failed'
        self.assertNotIn('flaky suite(s) tonight', self.page([retried]))
        self.assertNotIn('flaky suite(s) tonight', self.page([test('a', e2e, level='e2e', platform='android')]))

    def test_the_board_reads_without_javascript(self):
        page = self.page([test('a', 'test/unit/x_test.dart')])
        # Every block is in the page, in the default layout, before any script runs.
        board = page[page.index('<div id="board"'):page.index('<template id="block-')]
        self.assertEqual(re.findall(r'data-block="([a-z]+)"', board), [b['type'] for b in dash.DEFAULT_LAYOUT])
        self.assertEqual(board.count('class="board-row"'), len({b['row'] for b in dash.DEFAULT_LAYOUT}))
        # the generic blocks show their default settings: only the variants those choose are in the page
        self.assertIn('<div class="slot w-half"><section class="block" data-block="chart" data-name="Chart">'
                      '<h2><span data-show-metric="rate">Pass rate, night after night</span></h2>', board)
        self.assertIn('<h2><span data-show-metric="verified">Behaviours verified, night after night</span></h2>', board)
        self.assertNotIn(' hidden', board[:board.index('data-block="features"')])
        self.assertIn('<section class="block" data-block="table" data-name="Table"><h2>'
                      '<span data-show-rows="pair" data-show-cols="measures">Pyramid</span></h2>', board)
        self.assertIn('<h2><span data-show-rows="feature" data-show-cols="level" data-show-measure="behaviours">'
                      'Coverage by feature and level</span></h2>', board)
        # the script clones a template that holds every variant for each generic block
        for kind in dash.MULTI:
            self.assertIn(f'<template id="block-{kind}"><section class="block" data-block="{kind}"', page)
        self.assertNotIn('<script', board)
        # The theme picker and "Customise" stay hidden until the script shows them.
        self.assertIn('<div id="controls" class="controls" hidden>', page)
        self.assertIn('.sr-only{', page)
        self.assertIn('.controls[hidden]{display:none}', page)
        layout = re.search(r'<script id="board-default" type="application/json">(.*?)</script>', page).group(1)
        self.assertEqual(json.loads(layout), dash.DEFAULT_LAYOUT)
        self.assertIn(dash.BOARD_JS.read_text(encoding='utf-8'), page)

    def test_the_feature_by_level_block(self):
        page = self.page([test('an old database opens', 'test/integration/database_upgrade_test.dart', level='data')])
        template = page[page.index('<template id="block-table">'):]
        block = template[template.index('<div data-show-rows="feature" data-show-cols="level" data-show-measure="behaviours"'):]
        block = block[:block.index('</table>')]
        # one bar per row, its legend in the order of the pyramid, then the behaviours tested
        legend = re.findall(r'<span class="key"><span class="swatch lv-([a-z0-9]+)"></span>([^<]+)</span>', block)
        self.assertEqual(legend, [('unit', 'Unit'), ('widget', 'Widget'), ('data', 'Integration'), ('flow', 'Flow'),
                                  ('e2e', 'E2E'), ('golden', 'Golden')])
        self.assertIn('<th>Behaviours tested, by lowest level</th><th class="num">All levels</th>', block)
        self.assertIn('<span class="seg lv-data" data-level="data" data-count="1" style="width:33.3%" '
                      'title="Integration: 1 / 3"></span>', block)
        self.assertIn('aria-label="Integration 1, of 3 behaviours"', block)
        self.assertIn('<span>1 / 3</span> <span class="muted small">33.3%</span></td>', block)
        self.assertIn('aria-label="none, of 2 behaviours"', block)
        self.assertIn('aria-label="none, of 1 behaviour"', block)
        self.assertIn('<tr class="total"><th scope="row">Total</th>', block)
        self.assertIn('data-first-blocks="tiles pyramid rate verified features changes flaky"', page)

    def test_block_settings_and_their_default_variants(self):
        dash.main(['demo', '-o', str(self.dir / 'demo')])
        page = (self.dir / 'demo' / 'index.html').read_text(encoding='utf-8')
        options = json.loads(re.search(r'<script id="board-options" type="application/json">(.*?)</script>', page).group(1))
        self.assertEqual(options, json.loads(json.dumps(dash.OPTIONS)))
        for block, spec in dash.OPTIONS.items():
            self.assertIn(block, dash.BLOCKS)
            for name, option in spec.items():
                self.assertIn(option['kind'], ('show', 'atleast', 'limit'))
                self.assertIn(option['default'], [v for v, _ in option['values']])
                if option['kind'] == 'show' and block in dash.MULTI:
                    # the template holds a variant for every value (an attribute may list several values)
                    template = page[page.index(f'<template id="block-{block}">'):]
                    template = template[:template.index('</template>')]
                    for value, _ in option['values']:
                        self.assertRegex(template, rf'data-show-{name}="(?:[a-z0-9]+ )*{value}(?: [a-z0-9]+)*"')
                elif option['kind'] == 'show':
                    # one variant per value, only the default one shown
                    for value, _ in option['values']:
                        hidden = '' if value == option['default'] else ' hidden'
                        self.assertIn(f'data-show-{name}="{value}"{hidden}>', page)
        # the flaky list of the default layout: the items its threshold and count keep, and only those
        flips = re.findall(r'<li data-show-source="flaky" data-item-count data-atleast-flips="(\d+)"( hidden)?>',
                           list_card(page, 'flaky'))
        self.assertTrue(0 < len(flips) <= 20)
        self.assertTrue(all(int(n) >= 2 and not hidden for n, hidden in flips))
        errors = list_card(page, 'errors')
        self.assertTrue(0 < errors.count('<li ') <= 5)
        self.assertIn('data-none="count" hidden>', errors)

    def test_the_matrix_by_risk(self):
        (self.dir / 'behaviours.md').write_text(CATALOGUE + "| STRK-03 | Inconnu | X | ✅ | `unit/x#a` |\n",
                                                encoding='utf-8')
        page = self.page([test('an old database opens', 'test/integration/database_upgrade_test.dart', level='data'),
                          test('a 4-day streak', 'test/flows/relaunch_flow_test.dart', 'failed', level='flow'),
                          test('a', 'test/unit/x_test.dart')])
        table = page[page.index('<div data-show-rows="risk" data-show-cols="level" data-show-measure="behaviours" hidden>'):]
        table = table[:table.index('</table>')]
        rows = {head: (stack(cells), re.search(r'<span>(\d+ / \d+)</span>', cells).group(1))
                for head, cells in re.findall(r'<th scope="row">([^<]+)</th>(.*?)</tr>', table)}
        # H, M, L, then the unknown risk: each bar by lowest level, then the behaviours tested
        self.assertEqual(list(rows), ['High risk', 'Medium risk', 'Low risk', 'X risk', 'Total'])
        self.assertEqual(rows['High risk'], ({'data': 1}, '1 / 2'))
        self.assertEqual(rows['Medium risk'], ({}, '0 / 3'))
        self.assertEqual(rows['Low risk'], ({'flow': 1}, '1 / 1'))
        self.assertEqual(rows['X risk'], ({'unit': 1}, '1 / 1'))
        # the total's segments in the order of the pyramid
        self.assertEqual(rows['Total'], ({'unit': 1, 'data': 1, 'flow': 1}, '3 / 7'))
        self.assertEqual(list(rows['Total'][0]), ['unit', 'data', 'flow'])

    def test_the_charts_follow_their_period(self):
        history = self.dir / 'history.json'
        for day in range(1, 21):
            self.page([test('a', 'test/unit/x_test.dart', 'failed' if day % 3 else 'passed'),
                       test('an old database opens', 'test/integration/database_upgrade_test.dart', level='data')],
                      history, f'2026-11-{day:02d}')
        page = self.page([test('a', 'test/unit/x_test.dart')], history, '2026-11-21')
        template = page[page.index('<template id="block-chart">'):]
        template = template[:template.index('</template>')]
        for shown in ('data-show-metric="rate" data-show-filter="all"', 'data-show-metric="verified"'):
            charts = dict(re.findall(shown + r' data-show-period="(\d+)"(?: hidden)?>(.*?)</svg></div>', template))
            points = {value: chart.count('<circle') for value, chart in charts.items()}
            self.assertEqual(points, {'7': 7, '14': 14, '30': 21}, shown)
            first = {value: re.search(r'<title>([^ ]*): ', chart).group(1) for value, chart in charts.items()}
            self.assertEqual(first, {'7': '2026-11-15', '14': '2026-11-08', '30': '2026-11-01'}, shown)
        # the rate of one level or platform: the data test always passes, the unit test fails 2 nights in 3
        def last_rates(which):
            chart = re.search(rf'data-show-metric="rate" data-show-filter="{which}" data-show-period="7"'
                              r'(?: hidden)?>(.*?)</svg></div>', template).group(1)
            return re.findall(r'<title>[^ ]*: ([^<]*)</title>', chart)
        self.assertEqual(last_rates('data'), ['100.0%'] * 6)
        self.assertEqual(last_rates('unit'), ['100.0%', '0.0%', '0.0%', '100.0%', '0.0%', '0.0%', '100.0%'])
        self.assertEqual(last_rates('host')[-1], '100.0%')
        self.assertIn('not enough nights yet', re.search(
            r'data-show-filter="android" data-show-period="7" hidden>(.*?)</div>', template).group(1))
        # without settings, the template shows the rate of every test over 30 nights
        shown = re.findall(r'<div (data-show-[^>]*?)>', template)
        self.assertEqual([a for a in shown if not a.endswith(' hidden')],
                         ['data-show-metric="rate" data-show-filter="all" data-show-period="30"'])

    def test_the_most_frequent_errors(self):
        failures = ([test(f'a{i}', 'test/unit/a_test.dart', 'failed', message='kaboom alpha') for i in range(2)]
                    + [test('a2', 'test/widget/a_test.dart', 'failed', level='widget', message='kaboom alpha')]
                    + [test(f'b{i}', 'test/unit/b_test.dart', 'failed', message='broken beta') for i in range(2)]
                    + [test(word, f'test/unit/{word}_test.dart', 'failed', message=f'lone {word}')
                       for word in ('gamma', 'delta', 'epsilon', 'zeta', 'eta')])
        page = self.page(failures)
        template = page[page.index('<template id="block-list">'):]
        items = re.findall(r'<li data-show-source="errors" data-item-count( hidden)?><strong>×(\d+)</strong> '
                           r'<span class="sig">([^<]+)</span> <span class="muted">· ([^<]+)</span>', template)
        self.assertEqual([(n, sig, levels) for _, n, sig, levels in items],
                         [('3', 'kaboom alpha', 'Unit, Widget'), ('2', 'broken beta', 'Unit'),
                          ('1', 'lone delta', 'Unit'), ('1', 'lone epsilon', 'Unit'),
                          ('1', 'lone eta', 'Unit'), ('1', 'lone gamma', 'Unit'),
                          ('1', 'lone zeta', 'Unit')])
        # the default errors list shows the first 5
        self.assertEqual(re.findall(r'<span class="sig">([^<]+)</span>', list_card(page, 'errors')),
                         [sig for _, _, sig, _ in items[:5]])
        # the Failures tab lists the same groups in the same order
        failures_tab = page.split('id="panel-failures"')[1]
        order = [failures_tab.index(sig) for _, _, sig, _ in items]
        self.assertEqual(order, sorted(order))

    def test_the_empty_flaky_note_names_its_threshold(self):
        page = self.page([test('a', 'test/unit/x_test.dart')])
        flaky = list_card(page, 'flaky')
        self.assertIn('<p class="muted" data-none="count"><span data-show-source="flaky" data-show-flips="2">'
                      'No test flipped at least 2 times', flaky)
        self.assertEqual(flaky.count('No test'), 1)
        # the template holds a sentence per threshold, for the flaky and the chronic tests
        template = page[page.index('<template id="block-list">'):]
        template = template[:template.index('</template>')]
        for value, _ in dash.OPTIONS['list']['flips']['values']:
            self.assertIn(f'data-show-flips="{value}" hidden>No test flipped at least {value} times', template)
        for value, _ in dash.OPTIONS['list']['nights']['values']:
            self.assertIn(f'data-show-nights="{value}" hidden>No test has been red for at least {value} nights', template)

    def test_a_variant_may_list_several_values(self):
        self.assertEqual(dash.shows('number', {'metric': 'all rate'}), ' data-show-metric="all rate"')
        self.assertEqual(dash.shows('number', {'metric': 'all rate'}, {'metric': 'failed'}),
                         ' data-show-metric="all rate" hidden')
        self.assertEqual(dash.shows('chart', {'metric': 'rate', 'period': '7'}, {'metric': 'rate'}),
                         ' data-show-metric="rate" data-show-period="7" hidden')
        self.assertEqual(dash.variant('chart', 'period', '7', {'period': '7'}), ' data-show-period="7"')

    def test_renamed_blocks_become_generic_blocks_with_their_settings(self):
        presets = {b.get('preset') for b in dash.DEFAULT_LAYOUT}
        for old, new in dash.RENAMED.items():
            self.assertIn(old, presets ^ set(dash.RETIRED))
            self.assertNotIn(old, dash.BLOCKS)
            self.assertIn(new['type'], dash.MULTI)
            for name, value in new['opts'].items():
                self.assertIn(value, [v for v, _ in dash.OPTIONS[new['type']][name]['values']])
        for b in dash.DEFAULT_LAYOUT:
            for name, value in b.get('opts', {}).items():
                self.assertIn(value, [v for v, _ in dash.OPTIONS[b['type']][name]['values']])
        # every title of a generic block names a value of its setting
        for kind, titles in dash.BLOCK_TITLES.items():
            for name, values in titles.items():
                self.assertEqual([v for v, _ in values], [v for v, _ in dash.OPTIONS[kind][name]['values']])

    def test_a_number_block_shows_one_number_or_all(self):
        page = self.page([test('a', 'test/unit/x_test.dart'), test('b', 'test/unit/y_test.dart', 'failed')])
        template = page[page.index('<template id="block-number">'):]
        template = template[:template.index('</template>')]
        slots = re.findall(r'<div class="tile-slot" data-show-metric="([a-z ]+)"[^>]*><div class="tile[^"]*">'
                           r'<p class="tile-label">([^<]+)</p>', template)
        metrics = [v for v, _ in dash.OPTIONS['number']['metric']['values'] if v != 'all']
        # each tile shows for “all” and for its own metric
        self.assertEqual(sorted({m for m, _ in slots}), sorted(f'all {m}' for m in metrics))
        self.assertIn(('all failed', 'Failed'), slots)
        titles = dict(re.findall(r'<span data-show-metric="([a-z]+)"(?: hidden)?>([^<]+)</span>', template))
        self.assertEqual(titles['all'], 'Tonight’s numbers')
        self.assertEqual(titles['failed'], 'Failed')

    def test_feature_by_level_counts_behaviours(self):
        tests = [test('an old database opens at v1', 'test/integration/database_upgrade_test.dart', level='data'),
                 test('keeps its lists', 'test/integration/database_upgrade_test.dart', 'failed', level='data'),
                 test('a new list survives', 'test/flows/relaunch_flow_test.dart', level='flow'),
                 test('a 4-day streak', 'test/flows/relaunch_flow_test.dart', 'skipped', level='flow')]

        def matrix(tests):
            page = self.page(tests)
            table = page[page.index('<div data-show-rows="feature" data-show-cols="level" data-show-measure="behaviours"'):]
            table = table[table.index('<tbody>'):table.index('</table>')]
            return {head: (stack(cells), re.search(r'<span>(\d+) / \d+</span>', cells).group(1))
                    for head, cells in re.findall(r'<th scope="row">([^<]+)</th>(.*?)</tr>', table)}
        features = matrix(tests)
        # UPG-03 has an integration and a flow test: it counts once, in the lowest level, Integration; a failed
        # test still covers it
        self.assertEqual(features['Data: upgrade'], ({'data': 2}, '2'))
        # STRK-01's only test was skipped: it did not run, so it covers nothing
        self.assertEqual(features['Streak'], ({}, '0'))
        self.assertEqual(features['No feature'], ({}, '0'))
        # a server test, outside the table's levels, changes nothing
        server = tests + [test('keeps its lists on the server', 'test/integration/database_upgrade_test.dart',
                               level='server')]
        self.assertEqual(matrix(server)['Data: upgrade'], features['Data: upgrade'])
        # no test tonight: every bar is empty
        self.assertEqual(set(map(str, matrix([]).values())), {"({}, '0')"})
        # the table's levels are the pyramid's, server aside
        self.assertEqual([level for level, _ in dash.MATRIX_LEVELS],
                         [level for level in test_report.LEVELS if level != 'server'])

    def test_a_behaviour_proved_on_a_device_shows_its_proof(self):
        catalogue = CATALOGUE.replace(
            '📵 (acceptance test) |  |', '✅ | `docs/tests/v1-acceptance#STRK-02` |').replace(
            '| UPG-02 | Settings kept | H | ❌ |  |',
            '| UPG-02 | Settings kept | H | ✅ | `patrol_test/offline/upgrade#the settings are kept` |')
        # the emulator test of STRK-01 did not run tonight: the sheet is not its only proof
        catalogue = catalogue.replace('`flows/relaunch_flow#a 4-day streak`',
                                      '`patrol_test/streak#a streak on a phone`<br>`docs/tests/v1-acceptance#STRK-01` '
                                      '(part: a real phone)')
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        path = Path(folder.name) / 'behaviours.md'
        path.write_text(catalogue, encoding='utf-8')
        data = report([test('the settings are kept', 'patrol_test/offline/upgrade_test.dart', level='e2e',
                            platform='android')])
        rows = dash.read_catalogue(path)
        links = dash.link_behaviours(rows, data['tests'])
        cover = dash.coverage(rows, links, {t['key']: t['status'] for t in data['tests']})
        page = dash.build(data, dash.add_night(dash.empty_history(), data, '2026-12-05', cover), rows, 0, '2026-12-05')
        panel = page[page.index('id="panel-behaviours"'):]
        line = {i: re.search(rf'<tr[^>]*><td><code>{i}</code>.*?</tr>', panel, re.S).group(0)
                for i in ('UPG-02', 'STRK-02', 'UPG-03', 'STRK-01')}
        self.assertIn('✔ 1', line['UPG-02'])
        self.assertIn('phone acceptance sheet', line['STRK-02'])   # no test runs it at night
        self.assertNotIn('phone acceptance sheet', line['UPG-03'])
        self.assertNotIn('phone acceptance sheet', line['STRK-01'])
        # the emulator test counts in the E2E level
        self.assertIn('<span class="seg lv-e2e" data-level="e2e" data-count="1"', page)

    def test_the_stacked_bar_by_level_platform_and_pair(self):
        # UPG-03: an integration test on the host and a flow test on Android; its lowest level is Integration
        page = self.page([test('keeps its lists', 'test/integration/database_upgrade_test.dart', level='data'),
                          test('a new list survives', 'test/flows/relaunch_flow_test.dart', level='flow',
                               platform='android'),
                          test('x', 'test/unit/x_test.dart')])
        template = page[page.index('<template id="block-table">'):]
        template = template[:template.index('</template>')]

        def bars(rows):
            found = template[template.index(f'<div data-show-rows="{rows}" data-show-cols="level" '
                                            'data-show-measure="behaviours"'):]
            found = found[found.index('<tbody>'):found.index('</table>')]
            return {re.sub(r'<[^>]+>', '', head): (stack(cells), re.search(r'<span>(\d+ / \d+)</span>', cells).group(1))
                    for head, cells in re.findall(r'<tr[^>]*><th scope="row">(.*?)</th>(.*?)</tr>', found)}
        # by level: the Flow row does not count UPG-03, whose flow test only revalidates
        by_level = bars('level')
        self.assertEqual(by_level['Data'], ({'data': 1}, '1 / 6'))
        self.assertEqual(by_level['Flow'], ({}, '0 / 6'))
        self.assertEqual(by_level['Unit'], ({}, '0 / 6'))
        self.assertEqual(by_level['Total'], ({'data': 1}, '1 / 6'))
        # by platform: the host counts it in Integration, Android (the flow test) nowhere
        by_platform = bars('platform')
        self.assertEqual(by_platform['Host'], ({'data': 1}, '1 / 6'))
        self.assertEqual(by_platform['Android'], ({}, '0 / 6'))
        # by level and platform alike
        by_pair = bars('pair')
        self.assertEqual(by_pair['Data · host'], ({'data': 1}, '1 / 6'))
        self.assertEqual(by_pair['Flow · Android'], ({}, '0 / 6'))
        # a column per platform follows the same rule: Android has only the revalidation
        found = template[template.index('<div data-show-rows="feature" data-show-cols="platform" '
                                        'data-show-measure="behaviours"'):]
        found = found[found.index('<tbody>'):found.index('</table>')]
        cells = dict(re.findall(r'<th scope="row">([^<]+)</th>(.*?)</tr>', found))
        upgrade = re.findall(r'<span>(\d+) / \d+</span>', cells['Data: upgrade'])
        self.assertEqual(upgrade, ['1', '0', '0', '0', '1'])   # Host, Deno, Android, iOS, All platforms
        # the counts by level are written under the bar, not only in its title and label
        self.assertIn('<span class="muted small stack-counts" aria-hidden="true">Integration 1</span>', template)

    def test_the_level_colours_follow_the_base_theme(self):
        css = dash.theme_css()
        light = css[:css.index('@media')]
        dark = css[css.index('@media'):css.index(':root[data-palette=')]
        for level, (day, night) in dash.LEVEL_COLOURS.items():
            self.assertIn(f'--lv-{level}:{day}', light)
            self.assertEqual(dark.count(f'--lv-{level}:{night}'), 2)   # the system's dark and the chosen one
        self.assertNotIn('--lv-', css[css.index(':root[data-palette='):])
        self.assertEqual((dash.LEVEL_COLOURS['unit'][0], dash.LEVEL_COLOURS['data'][0]), ('#f2a600', '#008a17'))
        self.assertEqual(list(dash.LEVEL_COLOURS), [k for k, _ in dash.MATRIX_LEVELS])
        for level in dash.LEVEL_COLOURS:
            self.assertIn(f'.lv-{level}{{background:var(--lv-{level})}}', dash.CSS)

    def test_a_table_by_any_rows_and_columns(self):
        page = self.page([test('an old database opens', 'test/integration/database_upgrade_test.dart', level='data'),
                          test('a 4-day streak', 'test/flows/relaunch_flow_test.dart', 'failed', level='flow'),
                          test('x', 'test/unit/x_test.dart'),
                          test('fn', 'supabase/functions/a_test.ts', level='server', platform='deno'),
                          test('e', 'patrol_test/e_test.dart', 'failed', level='e2e', platform='android')])
        template = page[page.index('<template id="block-table">'):]
        template = template[:template.index('</template>')]

        def table(rows, cols, measure=None):
            mark = f'<div data-show-rows="{rows}" data-show-cols="{cols}"'
            mark += f' data-show-measure="{measure}"' if measure else ''
            found = template[template.index(mark):]
            found = found[found.index('<tbody>'):found.index('</table>')]
            return {re.sub(r'<[^>]+>', '', head): re.findall(r'<td class="num[^"]*">(?:<span>)?([^<]*)<', cells)
                    for head, cells in re.findall(r'<tr[^>]*><t[hd](?: scope="row")?>(.*?)</t[hd]>(.*?)</tr>', found)}
        # by feature: behaviours tested tonight, tests, failures, rate, total and average time
        by_feature = table('feature', 'measures')
        self.assertEqual(list(by_feature), ['No feature', 'Data: upgrade', 'Streak', 'No behaviour'])
        self.assertEqual(by_feature['No feature'][:2], ['0 / 1', '0'])
        self.assertEqual(by_feature['Data: upgrade'][:4], ['1 / 3', '1', '0', '100.0%'])
        self.assertEqual(by_feature['Streak'][:4], ['1 / 2', '1', '1', '0.0%'])
        self.assertEqual(by_feature['No behaviour'][:4], ['—', '3', '1', '66.7%'])
        # by level and platform: tests, a column per platform, every platform, and the total
        by_level = table('level', 'platform', 'tests')
        self.assertEqual(by_level['Unit'], ['1', '0', '0', '0', '1'])
        self.assertEqual(by_level['Server'], ['0', '1', '0', '0', '1'])
        self.assertEqual(by_level['E2E'], ['0', '0', '1', '0', '1'])
        self.assertEqual(by_level['Total'], ['3', '1', '1', '0', '5'])
        # a level has one name, in the rows as in the columns (but by behaviour: BEHAVIOURS_NOTE explains it)
        level_by_level = template[template.index('<div data-show-rows="level" data-show-cols="level" data-show-measure="tests"'):]
        level_by_level = level_by_level[:level_by_level.index('</thead>')]
        self.assertEqual(re.findall(r'<th class="num">([^<]+)</th>', level_by_level),
                         ['Unit', 'Widget', 'Data', 'Flow', 'E2E', 'Golden', 'Server', 'All levels'])
        # failures by feature and level: the e2e failure proves no behaviour
        failed = table('feature', 'level', 'failed')
        self.assertEqual(failed['No behaviour'], ['0', '0', '0', '0', '1', '0', '0', '1'])
        self.assertEqual(failed['Streak'], ['0', '0', '0', '1', '0', '0', '0', '1'])
        # by level, the measures: the levels of the report, summed over platforms, with their rate night after night
        self.assertEqual(list(table('level', 'measures')), ['Unit', 'Data', 'Flow', 'E2E', 'Server'])
        self.assertIn('rate server: not enough nights yet', template)
        self.assertIn('>Measures by level</span>', template)
        self.assertIn('>Tests by level</span>', template)
        self.assertIn('>Failures by level and platform, then by level</span>', template)
        # titles follow the settings
        self.assertIn('<span data-show-rows="feature" data-show-cols="platform" data-show-measure="rate" hidden>'
                      'Pass rate by feature and platform</span>', template)
        self.assertIn('<span data-show-rows="risk" data-show-cols="measures" hidden>Measures by risk</span>', template)
        # the notes: the pyramid's for tests, the behaviours' for coverage
        notes = re.findall(r'<p class="muted small" ([^>]*)>(\w+)', template)
        self.assertEqual(notes, [('data-show-cols="measures" hidden', 'Total'),
                                 ('data-show-cols="level platform" data-show-measure="tests failed rate duration" hidden',
                                  'Total'),
                                 ('data-show-cols="level" data-show-measure="behaviours"', 'By'),
                                 ('data-show-cols="platform" data-show-measure="behaviours" hidden', 'By'),
                                 ('data-show-cols="measures" data-show-rows="feature risk" hidden', 'Behaviours'),
                                 ('data-show-cols="measures" data-show-rows="feature risk" hidden', 'A'),
                                 ('data-show-cols="level platform" data-show-measure="tests failed rate duration" data-show-rows="feature risk" hidden', 'A'),
                                 ('data-show-cols="level platform" data-show-measure="behaviours" data-show-rows="pair level platform" hidden', 'Rows')])
        # by measures, no total row: the note says the rows do not add up instead
        note = template[template.index('<p class="muted small" data-show-cols="measures" data-show-rows="feature risk" hidden>A '):]
        self.assertNotIn('total', note[:note.index('</p>')])

    def test_platforms_have_one_order_and_name_in_rows_and_columns(self):
        page = self.page([test('x', 'test/unit/x_test.dart'),
                          test('w', 'web/w_test.dart', 'failed', level='e2e', platform='web')])
        template = page[page.index('<template id="block-table">'):]
        template = template[:template.index('</template>')]
        by_platform = template[template.index('<div data-show-rows="platform" data-show-cols="platform" data-show-measure="tests"'):]
        by_platform = by_platform[:by_platform.index('</table>')]
        # a platform the dashboard does not know still gets its column, and the totals count it
        self.assertEqual(re.findall(r'<th class="num">([^<]+)</th>', by_platform),
                         ['Host', 'Deno', 'Android', 'iOS', 'web', 'All platforms'])
        self.assertEqual(re.findall(r'<th scope="row">([^<]+)</th>', by_platform), ['Host', 'web', 'Total'])
        total = by_platform[by_platform.index('<tr class="total">'):]
        self.assertEqual(re.findall(r'<td class="num[^"]*">(?:<span>)?([^<]*)<', total), ['1', '0', '0', '0', '1', '2'])
        self.assertNotIn('IOS', template)
        # the platform's notes speak of platforms, not levels
        note = template[template.index('<p class="muted small" data-show-cols="platform" data-show-measure="behaviours"'):]
        self.assertIn('of this platform', note[:note.index('</p>')])

    def test_the_board_tests_use_the_table_presets_of_the_page(self):
        # tool/test_test_dashboard_board.mjs copies these to test the migration of a board of lot 1
        self.assertEqual(dash.RENAMED['pyramid'], {'type': 'table', 'opts': {'rows': 'pair', 'cols': 'measures'}})
        self.assertEqual(dash.RENAMED['matrix'], {'type': 'table', 'opts': {'cols': 'level', 'measure': 'behaviours'}})
        presets = {b['preset']: b['opts'] for b in dash.DEFAULT_LAYOUT if b.get('preset') in ('pyramid', 'matrix')}
        self.assertEqual(presets, {'pyramid': {'rows': 'pair', 'cols': 'measures'},
                                   'matrix': {'rows': 'feature', 'cols': 'level', 'measure': 'behaviours'}})
        self.assertEqual({k: dash.RENAMED[k] for k in ('changes', 'errors', 'flaky')}, {
            'changes': {'type': 'list', 'opts': {'source': 'changes'}, 'defaults': {'count': 'all'}},
            'errors': {'type': 'list', 'opts': {'source': 'errors'}, 'defaults': {'count': '5'}},
            'flaky': {'type': 'list', 'opts': {'source': 'flaky'}, 'defaults': {'count': '20'}}})
        presets = {b['preset']: b['opts'] for b in dash.DEFAULT_LAYOUT if b['type'] == 'list'}
        self.assertEqual(presets, {'changes': {'source': 'changes', 'count': 'all'},
                                   'errors': {'source': 'errors', 'count': '5'},
                                   'flaky': {'source': 'flaky', 'count': '20'}})
        self.assertEqual({k: (v['default'], v.get('when')) for k, v in dash.OPTIONS['list'].items()},
                         {'source': ('changes', None), 'flips': ('2', {'source': ['flaky']}),
                          'nights': ('7', {'source': ['chronic']}), 'count': ('10', None)})
        self.assertEqual({k: v['default'] for k, v in dash.OPTIONS['table'].items()},
                         {'rows': 'feature', 'cols': 'level', 'measure': 'behaviours'})
        self.assertEqual({k: v.get('when') for k, v in dash.OPTIONS['table'].items()},
                         {'rows': None, 'cols': None, 'measure': {'cols': ['level', 'platform']}})

    def test_a_menu_depends_only_on_settings_of_its_block(self):
        for block, spec in dash.OPTIONS.items():
            for name, option in spec.items():
                for other, values in option.get('when', {}).items():
                    self.assertIn(other, spec, f'{block}.{name}')
                    self.assertNotEqual(other, name)
                    self.assertTrue(set(values) <= {v for v, _ in spec[other]['values']}, f'{block}.{name}')

    def test_setting_names_fit_the_script(self):
        # tool/test_dashboard_board.js reads data-(show|atleast|item)-<name> with [a-z]+
        for block, spec in dash.OPTIONS.items():
            for name in spec:
                self.assertRegex(name, r'^[a-z]+$', block)

    def test_decide_follows_the_settings(self):
        def entry(source, **at):
            return {'show': {'source': source}, 'atleast': at, 'items': ['count']}
        flaky = [entry('flaky', flips=3), entry('flaky', flips=1), entry('flaky', flips=2)]
        self.assertEqual(dash.decide('list', flaky, {'source': 'flaky'}), ([False, True, False], {'count': False}))
        self.assertEqual(dash.decide('list', flaky, {'source': 'flaky', 'flips': '4'}), ([True] * 3, {'count': True}))
        # the count keeps the first items of the chosen source only
        errors = [entry('changes')] * 2 + [entry('errors')] * 7
        hidden, _ = dash.decide('list', errors, {'source': 'errors', 'count': '5'})
        self.assertEqual(hidden, [True] * 2 + [False] * 5 + [True] * 2)
        hidden, _ = dash.decide('list', errors, {'count': 'all'})
        self.assertEqual(hidden, [False] * 2 + [True] * 7)
        # the chronic tests by their nights, at least 7 by default
        chronic = [entry('chronic', nights=3), entry('chronic', nights=8)]
        self.assertEqual(dash.decide('list', chronic, {'source': 'chronic'})[0], [True, False])
        self.assertEqual(dash.decide('list', chronic, {'source': 'chronic', 'nights': '3'})[0], [False, False])
        # an item listed for several sources shows for each of them
        both = [entry('changes new'), entry('changes recovered')]
        self.assertEqual(dash.decide('list', both, {'source': 'new'})[0], [False, True])
        self.assertEqual(dash.decide('list', both, {})[0], [False, False])

    def test_every_theme_has_its_colours_and_an_option(self):
        page = self.page([test('a', 'test/unit/x_test.dart')])
        for value, label in dash.THEMES:
            base = f' data-base="{dash.THEME_BASES[value]}"' if value in dash.THEME_BASES else ''
            self.assertIn(f'<option value="{value}"{base}>{html.escape(label)}</option>', page)
            if value in dash.THEME_BASES:
                # the example's themes.css sets its colours, the page its own variables on top
                self.assertIn(f':root[data-palette="{value}"] {{', page)
                rule = re.search(r':root\[data-palette="%s"\]\{([^}]*)\}' % value, page).group(1)
                for var in dash.OWN_VARS:
                    self.assertIn(var + ':', rule)
        # light and dark: the example's data-theme, over its base colours
        for selector in (':root{--page:', ':root:not([data-theme="light"]){--page:', ':root[data-theme="dark"]{--page:'):
            self.assertIn(selector, page)
        # The early script only applies a listed theme, on its base.
        listed = json.loads(re.search(r'b=(\{.*?\}),d=', page).group(1))
        self.assertEqual(listed, dash.THEME_BASES)
        self.assertEqual(set(listed) | {'', 'light', 'dark'}, {t for t, _ in dash.THEMES})
        self.assertEqual(len(dash.THEMES), len({t for t, _ in dash.THEMES}))
        # the example's sheets, verbatim, without its secret themes
        self.assertIn(dash.EXAMPLE_CSS.read_text(encoding='utf-8'), page)
        self.assertNotIn('data-palette="snes"', page)
        # after them, text takes the page's readable inks (the example's --accent and --muted can fall under 4.5:1)
        own = page[page.index(dash.CSS.strip()[:40]):]
        self.assertIn('a,.eyebrow,.controls select,.settings>summary,.ctl-link{color:var(--link)}', own)
        self.assertIn('.head .meta,.kpi .lbl,.tabbar label', own)
        self.assertIn('background:var(--link);border-color:var(--link);color:var(--surface)}', own)
        # the example's matrix rule would centre and capitalise our row headers
        self.assertIn('.matrix tbody th{text-transform:none;letter-spacing:0;text-align:left;white-space:normal}', own)

    def test_every_theme_keeps_its_text_readable(self):
        self.assertAlmostEqual(dash.contrast('#000000', '#ffffff'), 21, places=3)
        for name, v in dash.theme_vars().items():
            for ink in ('--ink', '--ink2', '--link', '--good-ink', '--bad-ink'):
                for background in ('--surface', '--page', '--risk'):
                    with self.subTest(theme=name, ink=ink, background=background):
                        self.assertGreaterEqual(dash.contrast(v[ink], v[background]), dash.TEXT_CONTRAST)

    def test_a_script_that_would_close_its_tag_is_refused(self):
        original = dash.BOARD_JS
        bad = self.dir / 'bad.js'
        dash.BOARD_JS = bad
        self.addCleanup(setattr, dash, 'BOARD_JS', original)
        for text in ('var a = "</SCRIPT>";', 'var a = "<!--";', 'var a = "<script";'):
            bad.write_text(text, encoding='utf-8')
            with self.assertRaises(ValueError):
                dash.board({name: [''] for name in dash.BLOCKS if name not in dash.MULTI},
                           {name: lambda opts, full: '' for name in dash.MULTI})
        # the page and the script read the theme from the same key
        self.assertIn(json.dumps(dash.THEME_KEY), original.read_text(encoding='utf-8'))

    def test_history_drives_new_failures_and_archive(self):
        history = self.dir / 'history.json'
        self.page([test('a', 'test/unit/x_test.dart')], history, '2026-12-04')
        page = self.page([test('a', 'test/unit/x_test.dart', 'failed', message='boom')], history)
        self.assertIn('1 new', page)
        self.assertIn('✖ new', page)
        self.assertIn('Archive <span class="cnt">· 2</span>', page)
        self.assertEqual(len(json.loads(history.read_text())['nights']), 2)

    def test_demo_shows_every_block(self):
        dash.main(['demo', '-o', str(self.dir / 'demo')])
        data = json.loads((self.dir / 'demo' / 'history.json').read_text())
        self.assertEqual(len(data['nights']), 30)
        args = ['page', '--report', str(self.dir / 'demo' / 'report.json'), '--history',
                str(self.dir / 'demo' / 'history.json'), '--night', '2026-12-05', '-o', str(self.dir / 'demo.html')]
        self.assertEqual(dash.main(args), 0)
        page = (self.dir / 'demo.html').read_text(encoding='utf-8')
        self.assertEqual(page, (self.dir / 'demo' / 'index.html').read_text(encoding='utf-8'))
        for text in ('flips', 'red for', '✖ new', '✔ recovered'):
            self.assertIn(text, page)
        self.assertGreater(page.count('<circle'), 30)

    def test_the_page_is_in_english(self):
        # every text and label of the page, the catalogue's names and texts included (all in English since
        # 12 December 2026: nothing is marked lang="fr" any more)
        dash.main(['demo', '-o', str(self.dir / 'demo')])
        page = (self.dir / 'demo' / 'index.html').read_text(encoding='utf-8')
        self.assertIn('<html lang="en">', page)
        self.assertIn('<title>PonderIn tests · ', page)
        self.assertIn('A line-coverage measure will come once a files → feature table exists.', page)
        body = re.sub(r'<(script|style)[^>]*>.*?</\1>', '', page[page.index('<body'):], flags=re.S)
        self.assertNotIn('lang="fr"', page)
        texts = [html.unescape(t).strip() for t in re.split(r'<[^>]+>', body)]
        texts += [html.unescape(a) for a in re.findall(r'(?:aria-label|title|placeholder|data-name)="([^"]*)"', body)]
        texts += re.findall(r'"label": "([^"]*)"', page)
        french = re.compile(r'[éèêàçùôîâ]|\b(nuits?|niveaux?|risque|comportements?|aucun|inconnu|sans|échecs?|passés|'
                            r'ignorés|tous|toutes|statut|taux|tableau|graphique|liste|chiffres?|mesures?|pyramide|'
                            r'lancement|rangée|colonnes?|largeur|lignes|filtre|personnaliser|ajouter|retirer|pleine|'
                            r'glisser|affichage|thème|système|clair|sombre|nouveaux?|bascules?|rouges?|depuis|fois|instables?|'
                            r'chroniques?|rétablis?)\b', re.I)
        self.assertEqual(sorted({t for t in texts if t and french.search(t)}), [])
        # the catalogue texts are shown as they are, so the check above read them
        for row in dash.read_catalogue(dash.CATALOGUE)[:20]:
            self.assertIn(f'<td>{html.escape(row["text"], quote=True)}</td>', page)
        script = dash.BOARD_JS.read_text(encoding='utf-8')
        strings = re.findall(r'"([^"\\]*)"', re.sub(r'//[^\n]*', '', script))
        self.assertEqual([t for t in strings if french.search(t)], [])

    def test_a_first_seen_failure_is_new_and_nights_are_normalised(self):
        history = self.dir / 'history.json'
        self.page([test('a', 'test/unit/a_test.dart')], history, '20261204')
        page = self.page([test('a', 'test/unit/a_test.dart'), test('b', 'test/unit/b_test.dart', 'failed')],
                         history, '2026-12-05')
        self.assertIn('1 new', page)
        failures = page.split('id="panel-failures"')[1]
        self.assertIn('· new', failures)
        self.assertEqual([n['night'] for n in json.loads(history.read_text())['nights']],
                         ['2026-12-05', '2026-12-04'])
        self.assertFalse((self.dir / 'history.json.partial').exists())

    def test_an_older_night_is_refused(self):
        history = self.dir / 'history.json'
        self.page([test('a', 'test/unit/x_test.dart')], history, '2026-12-03')
        with self.assertRaises(SystemExit):
            self.page([test('a', 'test/unit/x_test.dart', 'failed')], history, '2026-12-02')
        self.assertEqual(len(json.loads(history.read_text())['nights']), 1)

    def test_tiles_count_chronic_flaky_delta_and_recovered(self):
        history = self.dir / 'history.json'
        days = ['F'] * 8 + ['P', 'F', 'P', 'F']   # c: red 8 nights then flips
        for day, c in enumerate(days[:-1], start=1):
            self.page([test('c', 'test/unit/c_test.dart', 'failed' if c == 'F' else 'passed'),
                       test('r', 'test/unit/r_test.dart', 'failed' if day == len(days) - 1 else 'passed'),
                       test('k', 'test/unit/k_test.dart', 'failed' if day > len(days) - 8 else 'passed')],
                      history, f'2026-11-{day:02d}')
        # Last night: c fails again (new, 4 flips), r recovers, k red 8 nights (chronic), z is new.
        page = self.page([test('c', 'test/unit/c_test.dart', 'failed'),
                          test('r', 'test/unit/r_test.dart'),
                          test('k', 'test/unit/k_test.dart', 'failed'),
                          test('z', 'test/unit/z_test.dart')],
                         history, f'2026-11-{len(days):02d}')
        # the KPI row above the tabs
        kpis = page[page.index('<section class="kpis"'):page.index('<div class="tabwrap">')]
        kpi = lambda key: re.search(rf'data-kpi="{key}" class="kpi k-([a-z]+)"><div class="lbl">[^<]*</div>'
                                    r'<div class="val">([^<]*)</div>', kpis).groups()
        self.assertEqual(kpi('ratio'), ('fail', '50.0%'))
        self.assertIn('<span class="delta good" title="vs the night before">▲16.7 pt</span>', kpis)
        self.assertEqual(kpi('chronic'), ('crit', '1'))
        self.assertEqual(kpi('failed'), ('fail', '2'))
        self.assertEqual(kpi('passed'), ('pass', '2'))
        self.assertEqual(kpi('skipped'), ('idle', '0'))
        # the Number block, out of the default layout, keeps the name the Add bar shows
        self.assertIn('<template id="block-number"><section class="block" data-block="number" data-name="Number">', page)
        # the number block's tiles shown without settings: the variant not hidden
        number = page[page.index('<template id="block-number">'):]
        visible = re.sub(r'<div class="tile-slot"[^>]* hidden>.*?</div></div>', '', number[:number.index('</template>')])
        tile = lambda label: re.search(rf'{label}</p><p class="tile-value">([^<]*)</p><p class="tile-detail">([^<]*)',
                                       visible).groups()
        self.assertEqual(tile('Flaky'), ('1', f'≥ 3 flips over {dash.FLAKY_WINDOW} nights'))
        self.assertEqual(tile('Chronic')[0], '1')
        # every threshold has its own tile: c flips 4 times and r twice; k is red 8 nights, c 1
        def variants(name):
            return dict(re.findall(rf'data-show-{name}="([0-9])"(?: hidden)?><div class="tile[^"]*">'
                                   r'<p class="tile-label">[^<]+</p><p class="tile-value">([0-9]+)', page))
        self.assertEqual(variants('flips'), {'2': '2', '3': '1', '4': '1'})
        self.assertEqual(variants('chronic'), {'3': '1', '5': '1', '7': '1'})
        self.assertEqual(tile('Passed'), ('2', '1 recovered'))
        self.assertEqual(tile('Failed'), ('2', '1 new'))
        self.assertEqual(tile('Pass rate'), ('50.0%', '▲ 16.7 pt vs the night before'))
        # the list's sources: each its items, the thresholds on the items they count for
        template = page[page.index('<template id="block-list">'):]
        template = template[:template.index('</template>')]

        def listed(source):
            return re.findall(rf'<li data-show-source="(?:[a-z]+ )*{source}(?: [a-z]+)*" data-item-count((?: data-atleast-[a-z]+="[0-9]+")*)'
                              r'(?: hidden)?>(.*?)</li>', template)
        names = lambda source: [re.sub(r'<[^>]+>', '', html).split(' test/')[0].split(' · ')[0].split()[-1]
                                for _, html in listed(source)]
        self.assertEqual(names('changes'), ['c', 'r'])
        self.assertEqual(names('new'), ['c'])
        self.assertEqual(names('recovered'), ['r'])
        # each new failure and recovered test once in the template, shown for its source and for both
        self.assertEqual(template.count('c_test.dart</span></li>'), 1)
        self.assertIn('<ul class="list" data-show-source="changes new recovered"', template)
        self.assertEqual([at for at, _ in listed('flaky')], [' data-atleast-flips="4"', ' data-atleast-flips="2"'])
        self.assertEqual([at for at, _ in listed('chronic')], [' data-atleast-nights="8"'])
        self.assertIn('red for 8 nights', listed('chronic')[0][1])
        self.assertIn('<span data-show-source="chronic" hidden>Chronic failures</span>', template)

    def test_e2e_messages_are_not_published(self):
        page = self.page([test('login', 'patrol_test/login_test.dart', 'failed', 'e2e', 'android',
                               'account e2e@ponderin.test at https://abc.supabase.co refused'),
                          test('b', 'test/unit/b_test.dart', 'failed', message='see https://x.io/y for a@b.io')])
        self.assertNotIn('e2e@ponderin.test', page)
        self.assertNotIn('supabase.co', page)
        self.assertNotIn('a@b.io', page)
        self.assertIn('E2E message not published', page)
        self.assertIn('see &lt;url&gt; for &lt;e-mail&gt;', page)

    def test_e2e_note_links_the_e2e_run(self):
        e2e = report([test('login', 'patrol_test/login_test.dart', 'failed', 'e2e', 'android', 'boom')])
        e2e['run_url'] = 'https://github.com/LampeB/PonderIn/actions/runs/77'
        e2e['sources'] = ['e2e-android']
        flutter = report([test('a', 'test/unit/a_test.dart')])
        for name, data in (('e2e.json', e2e), ('flutter.json', flutter)):
            (self.dir / name).write_text(json.dumps(data), encoding='utf-8')
        test_report.main(['merge', str(self.dir / 'flutter.json'), str(self.dir / 'e2e.json'),
                          '-o', str(self.dir / 'merged.json')])
        dash.main(['page', '--report', str(self.dir / 'merged.json'), '--night', '2026-12-05', '--catalogue',
                   str(self.dir / 'behaviours.md'), '-o', str(self.dir / 'm.html')])
        page = (self.dir / 'm.html').read_text(encoding='utf-8')
        self.assertIn('<a href="https://github.com/LampeB/PonderIn/actions/runs/77">E2E run</a>', page)

    def test_unknown_report_schema_is_refused(self):
        path = self.dir / 'bad.json'
        path.write_text(json.dumps({'schema': 7, 'tests': []}), encoding='utf-8')
        with self.assertRaises(SystemExit):
            dash.main(['page', '--report', str(path), '-o', str(self.dir / 'x.html')])


FAKE_GH = """#!/usr/bin/env python3
import fnmatch, os, shutil, subprocess, sys
from pathlib import Path
args = sys.argv[1:]
if args[0] == 'api':
    runs = os.environ['FAKE_RUNS']
    if runs == 'error':
        sys.exit(1)
    jq = args[args.index('--jq') + 1]
    print(subprocess.run(['jq', '-r', jq], input=runs, capture_output=True, text=True, check=True).stdout, end='')
elif args[:2] == ['run', 'download']:
    pattern, folder = args[args.index('--pattern') + 1], Path(args[args.index('--dir') + 1])
    found = False
    source = Path(os.environ['FAKE_ARTIFACTS']) / args[2]
    for artifact in sorted(source.iterdir()) if source.is_dir() else []:
        if fnmatch.fnmatch(artifact.name, pattern):
            shutil.copytree(artifact, folder / artifact.name)
            found = True
    sys.exit(0 if found else 1)
"""


@unittest.skipUnless(shutil.which('bash') and shutil.which('jq') and sys.platform.startswith('linux'),
                     'GNU bash, date and jq')
class NightlyReports(unittest.TestCase):
    """tool/test_dashboard_reports.sh with a stand-in `gh` (artifacts laid out as gh does)."""

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        (self.root / 'bin').mkdir()
        gh = self.root / 'bin' / 'gh'
        gh.write_text(FAKE_GH, encoding='utf-8')
        gh.chmod(0o755)

    def artifact(self, run, name, file, tests):
        path = self.root / 'artifacts' / str(run) / name / file
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(report(tests)), encoding='utf-8')

    def collect(self, runs):
        env = dict(os.environ, PATH=f'{self.root / "bin"}:{os.environ["PATH"]}', GH_REPO='o/r',
                   GITHUB_RUN_ID='1', GITHUB_SERVER_URL='https://github.com', GITHUB_REPOSITORY='o/r',
                   FAKE_RUNS=runs if isinstance(runs, str) else json.dumps({'workflow_runs': runs}),
                   FAKE_ARTIFACTS=str(self.root / 'artifacts'))
        script = Path(dash.__file__).resolve().parent / 'test_dashboard_reports.sh'
        done = subprocess.run(['bash', str(script), str(self.root / 'out')], cwd=dash.ROOT, env=env,
                              capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stderr)
        return done.stdout

    def read(self, name):
        return json.loads((self.root / 'out' / name).read_text(encoding='utf-8'))

    @staticmethod
    def run_of(run_id, actor, hours_ago):
        import datetime
        at = datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(hours=hours_ago)
        return {'id': run_id, 'triggering_actor': {'login': actor}, 'created_at': at.strftime('%Y-%m-%dT%H:%M:%SZ')}

    def test_missing_reports_become_broken_runs(self):
        self.assertIn('E2E left out tonight', self.collect([]))
        for name, level in (('flutter.json', 'unit'), ('server.json', 'server')):
            self.assertEqual([(t['level'], t['name']) for t in self.read(name)['tests']],
                             [(level, test_report.NO_RESULTS)])
        self.assertFalse(list((self.root / 'out').glob('e2e-*')))

    def test_reports_and_only_the_recent_nightly_e2e_run(self):
        self.artifact(1, 'test-report-flutter', 'flutter.json', [test('a', 'test/unit/a_test.dart')])
        self.artifact(1, 'test-report-server', 'server.json',
                      [test('s', 'supabase/functions/_shared/s_test.ts', level='server', platform='deno')])
        for index in (0, 1):
            self.artifact(77, f'test-report-e2e-android-{index}', f'e2e-android-{index}.json',
                          [test(f'e{index}', 'patrol_test/q_test.dart', level='e2e', platform='android')])
        self.artifact(5, 'test-report-e2e-android-0', 'e2e-android-0.json', [test('manual', 'patrol_test/m_test.dart')])
        out = self.collect([self.run_of(5, 'LampeB', 1), self.run_of(77, 'github-actions[bot]', 6),
                            self.run_of(9, 'github-actions[bot]', 30)])
        self.assertIn('Nightly E2E run: 77', out)
        self.assertEqual(self.read('flutter.json')['tests'][0]['name'], 'a')
        self.assertEqual(self.read('server.json')['tests'][0]['name'], 's')
        self.assertEqual([self.read(f'e2e-android-{i}.json')['tests'][0]['name'] for i in (0, 1)], ['e0', 'e1'])

    def test_a_nightly_e2e_run_without_report_is_broken(self):
        self.collect([self.run_of(88, 'github-actions[bot]', 2)])
        data = self.read('e2e-android-missing.json')
        self.assertEqual([(t['level'], t['name']) for t in data['tests']], [('e2e', test_report.NO_RESULTS)])
        self.assertTrue(data['run_url'].endswith('/actions/runs/88'))

    def test_unlisted_e2e_runs_are_broken(self):
        self.assertIn('could not be listed', self.collect('error'))
        self.assertEqual(self.read('e2e-android-missing.json')['tests'][0]['level'], 'e2e')

if __name__ == '__main__':
    unittest.main()
