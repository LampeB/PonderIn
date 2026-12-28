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
    def run_main(self, expected, pages, *options, head=None):
        """Exit code and output of the script, with GitHub's two answers."""
        pull = {'commits': expected, 'head': {'sha': head or pages[-1][-1]['sha']}}
        output = io.StringIO()
        with (
            mock.patch.object(check, 'gh_json', side_effect=[pull, pages]) as gh_json,
            contextlib.redirect_stdout(output),
            contextlib.redirect_stderr(output),
        ):
            code = check.main(['184', *options])
        url = 'repos/{owner}/{repo}/pulls/184'
        listing = ('--paginate', '--slurp', f'{url}/commits?per_page=100')
        asked = [call.args for call in gh_json.call_args_list]
        self.assertEqual(asked, [(url,), (listing)][: len(asked)])
        return code, output.getvalue()

    def test_all_signed_passes(self):
        code, output = self.run_main(2, [[commit('a1'), commit('b2')]])
        self.assertEqual(code, 0)
        self.assertIn('2 commit(s)', output)

    def test_one_unsigned_commit_fails_and_is_named(self):
        unsigned = commit('b2', verified=False, reason='unsigned', message='Fix the voice')
        code, output = self.run_main(2, [[commit('a1'), unsigned]])
        self.assertEqual(code, 1)
        self.assertIn("b2 'Fix the voice': unsigned", output)
        self.assertIn('unsigned: replace these commits', output)
        self.assertNotIn('do not replace', output)
        self.assertNotIn('a1', output)

    def test_an_unsigned_commit_on_the_second_page_fails(self):
        first = [commit(f'a{i}') for i in range(100)]
        code, output = self.run_main(101, [first, [commit('z9', False, 'unknown_key')]])
        self.assertEqual(code, 1)
        self.assertIn('z9', output)
        self.assertIn('unknown_key', output)

    def test_a_signature_not_verified_yet_does_not_ask_to_replace(self):
        for reason in ('gpgverify_unavailable', 'gpgverify_error', 'unknown_key'):
            with self.subTest(reason=reason):
                code, output = self.run_main(1, [[commit('a1', False, reason)]])
                self.assertEqual(code, 1)
                self.assertIn(f': {reason}', output)
                self.assertIn('do not replace the commits yet', output)
                self.assertNotIn('unsigned: replace', output)

    def test_an_incomplete_list_fails(self):
        code, output = self.run_main(300, [[commit('a1')] * 250])
        self.assertEqual(code, 1)
        self.assertIn('250 of the 300', output)
        self.assertNotIn('replace', output)

    def test_the_expected_head_passes(self):
        code, _ = self.run_main(1, [[commit('a1')]], '--head', 'a1')
        self.assertEqual(code, 0)

    def test_a_run_for_an_older_head_fails(self):
        code, output = self.run_main(1, [[commit('b2')]], '--head', 'a1')
        self.assertEqual(code, 1)
        self.assertIn('now on b2, not on a1', output)

    def test_a_push_between_the_two_calls_fails(self):
        code, output = self.run_main(1, [[commit('b2')]], '--head', 'a1', head='a1')
        self.assertEqual(code, 1)
        self.assertIn('does not list the head a1', output)


if __name__ == '__main__':
    unittest.main()
