"""The V1 suites: all of them run in CI, with no account, no secret and no server."""
import re
import unittest
from pathlib import Path

from accounts import e2e_settings
from matrix import UMBRELLA, targets

ROOT = Path(__file__).resolve().parents[2]
SUITES = ROOT / 'patrol_test'
WORKFLOWS = ROOT / '.github' / 'workflows'


class MatrixTest(unittest.TestCase):
    def test_every_suite_at_the_root_runs(self):
        written = {path.relative_to(ROOT).as_posix() for path in SUITES.glob('*_test.dart')}
        self.assertEqual(written - {UMBRELLA}, set(targets('all')))

    def test_one_suite_or_the_umbrella_can_be_chosen(self):
        for target in [*targets('all'), UMBRELLA]:
            self.assertEqual(targets(target), [target])

    def test_unknown_and_account_targets_are_refused(self):
        for target in ('', 'patrol_test/missing_test.dart', 'patrol_test/accounts/auth_test.dart'):
            with self.subTest(target=target), self.assertRaises(ValueError):
                targets(target)


class NoAccountTest(unittest.TestCase):
    def test_the_suites_use_no_account_and_no_server(self):
        files = [path for path in SUITES.rglob('*.dart')
                 if 'accounts' not in path.relative_to(SUITES).parts]
        self.assertGreater(len(files), len(targets('all')))
        for path in files:
            imports = re.findall(r"""^(?:import|export)\s+['"]([^'"]+)""", path.read_text(encoding='utf-8'), re.M)
            for name in imports:
                with self.subTest(file=path.name, name=name):
                    self.assertNotRegex(name, r'accounts/|supabase|/remote/|providers/auth/')

    def test_the_workflows_of_v1_read_no_secret_and_no_switch(self):
        for name in ('e2e.yml', 'e2e-nightly.yml', 'e2e-offline.yml'):
            with self.subTest(name):
                workflow = (WORKFLOWS / name).read_text(encoding='utf-8')
                code = re.sub(r'^\s*#.*$', '', workflow, flags=re.M)
                self.assertNotRegex(code, r'\bsecrets\b|\bvars\b|\benvironment:|SUPABASE')

    def test_the_settings_hold_no_credential(self):
        self.assertEqual(set(e2e_settings()), {'TEST_MODE', 'TEST_LOCALE', 'TEST_CARD_LIMIT', 'SIMULATE_SPEECH'})


if __name__ == '__main__':
    unittest.main()
