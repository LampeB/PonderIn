import contextlib
import io
import unittest
from unittest import mock

import check_signed_commits as check


def commit(sha, verified=True, reason='valid', message='Title\n\nBody'):
    return {
        'sha': sha,
        'commit': {
            'message': message,
            'verification': {'verified': verified, 'reason': reason},
        },
    }


class SignedCommitsTest(unittest.TestCase):
    def run_main(self, expected, pages):
        """Exit code and output of the script, with GitHub's two answers."""
        output = io.StringIO()
        with (
            mock.patch.object(check, 'gh_json', side_effect=[{'commits': expected}, pages]),
            contextlib.redirect_stdout(output),
            contextlib.redirect_stderr(output),
        ):
            code = check.main(['184'])
        return code, output.getvalue()

    def test_all_signed_passes(self):
        code, output = self.run_main(2, [[commit('a1'), commit('b2')]])
        self.assertEqual(code, 0)
        self.assertIn('2 commit(s)', output)

    def test_one_unsigned_commit_fails_and_is_named(self):
        unsigned = commit('b2', verified=False, reason='unsigned', message='Fix the voice')
        code, output = self.run_main(2, [[commit('a1'), unsigned]])
        self.assertEqual(code, 1)
        self.assertIn('b2 "Fix the voice": unsigned', output)
        self.assertNotIn('a1', output)

    def test_an_unsigned_commit_on_the_second_page_fails(self):
        first = [commit(f'a{i}') for i in range(100)]
        code, output = self.run_main(101, [first, [commit('z9', False, 'unknown_key')]])
        self.assertEqual(code, 1)
        self.assertIn('z9', output)
        self.assertIn('unknown_key', output)

    def test_an_incomplete_list_fails(self):
        code, output = self.run_main(300, [[commit('a1')] * 250])
        self.assertEqual(code, 1)
        self.assertIn('250 of the 300', output)


if __name__ == '__main__':
    unittest.main()
