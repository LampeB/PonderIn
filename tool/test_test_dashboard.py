"""Tests of tool/test_dashboard.py: catalogue, history, failures and the page."""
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

CATALOGUE = """# Comportements

| ID | Comportement | R | Statut | Preuve |
|---|---|---|---|---|
| NOT-01 | before any feature heading | M | ❌ |  |

## 1. Données : mise à jour

| ID | Comportement | R | Statut | Preuve |
|---|---|---|---|---|
| UPG-01 | Base ancienne → l'app s'ouvre | E | ✅ | `integration/database_upgrade#an old database opens` |
| UPG-02 | Réglages gardés | E | ❌ |  |
| UPG-03 | Listes gardées | M | 🟡 (noms seulement) | `integration/database_upgrade#keeps its lists`<br>`flows/relaunch_flow#a new list` |

## 2. Série

| ID | Comportement | R | Statut | Preuve |
|---|---|---|---|---|
| STRK-01 | Série affichée | F | 🐞 (perdue hors ligne) | `flows/relaunch_flow#a 4-day streak` |
| STRK-02 | Appareil | M | 📵 (recette) |  |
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
                         ('Données : mise à jour', 'M', '🟡', '(noms seulement)'))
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

    def test_real_catalogue_and_ceiling(self):
        rows = dash.read_catalogue(dash.CATALOGUE)
        text = dash.CATALOGUE.read_text(encoding='utf-8')
        self.assertEqual(len(rows), len(re.findall(r'^\|\s*[A-Z]+-\d+\s*\|', text, re.M)))
        self.assertNotIn('?', {r['status'] for r in rows})
        self.assertTrue(all(r['feature'] for r in rows))
        ceiling = dash.read_ceiling(dash.CHECK_SCRIPT)
        self.assertIsInstance(ceiling, int)
        # check-behaviours.ps1 keeps the ceiling equal to the real count.
        self.assertEqual(ceiling, sum(r['risk'] == 'E' and r['status'] == '❌' for r in rows))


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
        self.assertEqual(dash.signature(''), '(sans message)')

    def test_public_messages(self):
        token = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.c2lnbmF0dXJl'
        text = f'GET https://abc.supabase.co/rest/v1/x?k=1 as e2e@ponderin.test with {token}'
        self.assertEqual(dash.scrub(text), 'GET <url> as <e-mail> with <jeton>')
        self.assertEqual(dash.shown_message(test('a', 'patrol_test/q_test.dart', 'failed', 'e2e', 'android',
                                                 'login e2e@ponderin.test refused')), '')
        self.assertIn('<url>', dash.signature('timeout on https://abc.supabase.co/auth'))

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
                         '--dart-define-from-file=test.accounts.env.json -d <device-id>')

    def test_one_rounding(self):
        self.assertEqual(dash.show_percent(dash.pass_rate(2, 1)), '66,7 %')
        self.assertEqual(dash.show_percent(dash.pass_rate(0, 0)), '—')
        self.assertEqual(dash.show_duration(65000), '65,0 s')
        self.assertEqual(dash.show_duration(125000), '2 min 05 s')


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
        for text in ('Pyramide', 'Couverture par fonctionnalité', 'Tests instables', 'Échecs · 1', 'Archive · 1',
                     'Nuit du 5 décembre 2026', 'lancement(s) cassé(s)', 'UPG-02', 'Données <span class="muted">· hôte'):
            self.assertIn(text, page)
        self.assertNotIn('<script', page)

    def test_history_drives_new_failures_and_archive(self):
        history = self.dir / 'history.json'
        self.page([test('a', 'test/unit/x_test.dart')], history, '2026-12-04')
        page = self.page([test('a', 'test/unit/x_test.dart', 'failed', message='boom')], history)
        self.assertIn('1 nouveau(x)', page)
        self.assertIn('✖ nouveau', page)
        self.assertIn('Archive · 2', page)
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
        for text in ('bascules', 'rouge depuis', '✖ nouveau', '✔ rétabli'):
            self.assertIn(text, page)
        self.assertGreater(page.count('<circle'), 30)

    def test_a_first_seen_failure_is_new_and_nights_are_normalised(self):
        history = self.dir / 'history.json'
        self.page([test('a', 'test/unit/a_test.dart')], history, '20261204')
        page = self.page([test('a', 'test/unit/a_test.dart'), test('b', 'test/unit/b_test.dart', 'failed')],
                         history, '2026-12-05')
        self.assertIn('1 nouveau(x)', page)
        failures = page.split('id="panel-failures"')[1]
        self.assertIn('· nouveau', failures)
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
        tile = lambda label: re.search(rf'{label}</p><p class="tile-value">([^<]*)</p><p class="tile-detail">([^<]*)',
                                       page).groups()
        self.assertEqual(tile('Instables'), ('1', f'≥ 3 bascules sur {dash.FLAKY_WINDOW} nuits'))
        self.assertEqual(tile('Chroniques')[0], '1')
        self.assertEqual(tile('Passés'), ('2', '1 rétabli(s)'))
        self.assertEqual(tile('Échoués'), ('2', '1 nouveau(x)'))
        self.assertEqual(tile('Taux de réussite'), ('50,0 %', '▲ 16,7 pt vs nuit d’avant'))

    def test_e2e_messages_are_not_published(self):
        page = self.page([test('login', 'patrol_test/login_test.dart', 'failed', 'e2e', 'android',
                               'account e2e@ponderin.test at https://abc.supabase.co refused'),
                          test('b', 'test/unit/b_test.dart', 'failed', message='see https://x.io/y for a@b.io')])
        self.assertNotIn('e2e@ponderin.test', page)
        self.assertNotIn('supabase.co', page)
        self.assertNotIn('a@b.io', page)
        self.assertIn('Message E2E non publié', page)
        self.assertIn('see &lt;url&gt; for &lt;e-mail&gt;', page)

    def test_unknown_report_schema_is_refused(self):
        path = self.dir / 'bad.json'
        path.write_text(json.dumps({'schema': 7, 'tests': []}), encoding='utf-8')
        with self.assertRaises(SystemExit):
            dash.main(['page', '--report', str(path), '-o', str(self.dir / 'x.html')])


@unittest.skipUnless(shutil.which('bash') and sys.platform.startswith('linux'), 'GNU bash and date')
class NightlyReports(unittest.TestCase):
    """tool/test_dashboard_reports.sh with a stand-in `gh` that finds nothing."""

    def test_missing_reports_become_broken_runs(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        root = Path(folder.name)
        (root / 'bin').mkdir()
        gh = root / 'bin' / 'gh'
        gh.write_text('#!/bin/sh\nif [ "$1" = run ]; then exit 1; fi\necho ""\n', encoding='utf-8')
        gh.chmod(0o755)
        env = dict(os.environ, PATH=f'{root / "bin"}:{os.environ["PATH"]}', GH_REPO='o/r', GITHUB_RUN_ID='1')
        script = Path(dash.__file__).resolve().parent / 'test_dashboard_reports.sh'
        done = subprocess.run(['bash', str(script), str(root / 'out')], cwd=dash.ROOT, env=env,
                              capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertIn('E2E left out tonight', done.stdout)
        for name, level in (('flutter.json', 'unit'), ('server.json', 'server')):
            data = json.loads((root / 'out' / name).read_text(encoding='utf-8'))
            self.assertEqual([(t['level'], t['name']) for t in data['tests']], [(level, test_report.NO_RESULTS)])


if __name__ == '__main__':
    unittest.main()
