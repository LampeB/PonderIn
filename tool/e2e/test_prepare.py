import json
import os
import unittest
from unittest.mock import patch
from uuid import UUID

from accounts import e2e_settings, scenarios
from prepare import prepare


class PrepareTest(unittest.TestCase):
    def prepare(self, target):
        """Prepares a build for one target; returns what it writes, and all the accounts."""
        credentials = {
            scenario: dict(user_id=str(UUID(int=i)), email=f'test-{i}@example.invalid',
                           password=f'fixture-{i}', username=f'fixture_{i}', extra='not for APK')
            for i, scenario in enumerate(scenarios(), 1)
        }
        with patch.dict(os.environ, {
            'SUPABASE_URL': 'https://test.invalid',
            'SUPABASE_ANON_KEY': 'fixture-anon',
            'E2E_ACCOUNTS_JSON': json.dumps(credentials),
            'E2E_TARGET': target,
        }), patch('accounts.write_private') as write:
            prepare()
        return write.call_args.args, credentials

    def test_each_build_contains_only_the_target_account_fields(self):
        catalog = scenarios()
        for target in {entry['file'] for entry in catalog.values()}:
            with self.subTest(target=target):
                (destination, config), credentials = self.prepare(target)
                self.assertEqual(destination, '.env.json')
                self.assertEqual({key: config[key] for key in e2e_settings()}, e2e_settings())
                selected = json.loads(config['TEST_ACCOUNTS_JSON'])
                self.assertEqual(set(selected),
                                 {scenario for scenario, entry in catalog.items() if entry['file'] == target})
                self.assertLess(len(selected), len(credentials))
                self.assertTrue(all('extra' not in account for account in selected.values()))

    def test_a_target_without_account_is_refused(self):
        for target in ('all', '', 'patrol_test/quiz_test.dart', 'patrol_test/accounts/missing_test.dart'):
            with self.subTest(target=target), self.assertRaises(ValueError):
                self.prepare(target)
