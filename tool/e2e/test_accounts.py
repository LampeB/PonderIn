import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest
from uuid import UUID

from accounts import scenarios, validate_accounts
from provision import provision


class AccountsTest(unittest.TestCase):
    def test_catalog_covers_every_declaration_once(self):
        found = {}
        for path in Path('patrol_test/accounts').glob('*_test.dart'):
            for scenario in re.findall(r"accountOf\(\s*'([^']+)'", path.read_text(encoding='utf-8')):
                self.assertNotIn(scenario, found)
                found[scenario] = path.as_posix()
        self.assertEqual(found, {key: row['file'] for key, row in scenarios().items()})
        self.assertGreater(len(found), 0)

    def test_duplicate_accounts_and_missing_scenario_are_rejected(self):
        first = dict(user_id=str(UUID(int=1)), email='a@example.invalid', password='x', username='a')
        for second in [dict(first, email='b@example.invalid'), dict(first, user_id=str(UUID(int=2)), email=' A@EXAMPLE.INVALID ')]:
            with self.assertRaises(ValueError):
                validate_accounts({'quiz.a': first, 'quiz.b': second}, ['quiz.a', 'quiz.b'])
        with self.assertRaises(ValueError):
            validate_accounts({'quiz.a': first}, ['quiz.b'])

    def test_provision_is_resumable_and_never_rotates_or_resets(self):
        users, calls = [], []
        fail_enroll = True

        def request(method, path, body=None):
            nonlocal fail_enroll
            calls.append((method, path))
            if method == 'GET':
                return {'users': users}
            if path == '/auth/v1/admin/users':
                user = dict(body, id=str(UUID(int=len(users) + 1)))
                users.append(user)
                return user
            if path == '/rest/v1/rpc/enroll_e2e_account':
                if fail_enroll:
                    fail_enroll = False
                    raise TimeoutError('interrupted enrollment')
                return None
            self.fail('Unexpected endpoint')

        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'accounts.json'
            with self.assertRaises(TimeoutError):
                provision(request, ['quiz.a', 'quiz.b'], path)
            password = json.loads(path.read_text())['quiz.a']['password']
            result = provision(request, ['quiz.a', 'quiz.b'], path)
            self.assertEqual(password, result['quiz.a']['password'])
            self.assertNotEqual(result['quiz.a']['user_id'], result['quiz.b']['user_id'])
            self.assertEqual(len(users), 2)
            self.assertEqual(result, provision(request, ['quiz.a', 'quiz.b'], path))
            self.assertEqual(len(users), 2)
            if os.name == 'nt':
                # Verify the persisted ACL through Windows, including after
                # replacing an earlier copy during resume.
                subprocess.run(['powershell.exe', '-NoProfile', '-Command', '''
                    $ErrorActionPreference = 'Stop'
                    $acl = [System.IO.File]::GetAccessControl($env:E2E_FIXTURE_ACCOUNT_FILE)
                    $rules = $acl.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier])
                    $user = [System.Security.Principal.WindowsIdentity]::GetCurrent().User
                    if (!$acl.AreAccessRulesProtected -or $rules.Count -ne 1 -or
                        $rules[0].IdentityReference -ne $user -or $rules[0].IsInherited -or
                        $rules[0].AccessControlType -ne 'Allow' -or
                        $rules[0].FileSystemRights -ne 'FullControl') { exit 1 }
                '''], env={**os.environ, 'E2E_FIXTURE_ACCOUNT_FILE': str(path)}, check=True)
            else:
                self.assertEqual(path.stat().st_mode & 0o777, 0o600)
            # Credentials are required to resume existing accounts; don't take over.
            path.unlink()
            with self.assertRaises(ValueError):
                provision(request, ['quiz.a'], path)
        self.assertFalse(any(method in ('PUT', 'DELETE') or 'reset' in path for method, path in calls))


    def test_recover_rotates_only_this_tools_accounts_after_a_lost_backup(self):
        users = [
            dict(id=str(UUID(int=1)), email='', app_metadata={}),
            dict(id=str(UUID(int=2)), email='', app_metadata={}),
        ]
        catalog = ['quiz.a', 'quiz.b']
        import hashlib
        for user, scenario in zip(users, catalog):
            suffix = hashlib.sha256(scenario.encode()).hexdigest()[:20]
            user['email'] = f'vocabkr-e2e-{suffix}@example.invalid'
            user['app_metadata'] = {'e2e_managed_by': 'vocabkr', 'e2e_scenario_id': scenario}
        puts = []

        def request(method, path, body=None):
            if method == 'GET':
                return {'users': users}
            if method == 'PUT':
                puts.append((path, body['password']))
                return next(u for u in users if path.endswith(u['id']))
            if path == '/rest/v1/rpc/enroll_e2e_account':
                return None
            self.fail(f'Unexpected endpoint {method} {path}')

        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'accounts.json'
            with self.assertRaises(ValueError):
                provision(request, catalog, path)
            self.assertEqual(puts, [])
            result = provision(request, catalog, path, recover=True)
            self.assertEqual([p for p, _ in puts],
                             [f'/auth/v1/admin/users/{u["id"]}' for u in users])
            for (_, password), scenario, user in zip(puts, catalog, users):
                self.assertEqual(result[scenario]['password'], password)
                self.assertEqual(result[scenario]['user_id'], user['id'])
            # A second run with the restored file rotates nothing.
            provision(request, catalog, path, recover=True)
            self.assertEqual(len(puts), 2)
            # An account this tool did not create is never taken over.
            path.unlink()
            users[0]['app_metadata'] = {}
            with self.assertRaises(ValueError):
                provision(request, catalog, path, recover=True)
            self.assertEqual(len(puts), 2)


if __name__ == '__main__':
    unittest.main()
