"""Tests of tool/codex-review.sh with stand-ins for cygpath, flutter and codex.

The launcher runs on Thomas's Windows PC (Git Bash, Codex); these tests run
it under bash with fake tools, to check what it refuses and when it exits 0.
Run: cd tool && python3 -m unittest test_codex_review
"""

from __future__ import annotations

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / 'codex-review.sh'
REPO = Path(__file__).resolve().parent.parent

CYGPATH = '#!/bin/bash\necho "$2"\n'
FLUTTER = '#!/bin/bash\necho "pub get"\n'
# Writes the report named by -o; REPORT chooses its last line, FAIL its exit.
CODEX = '''#!/bin/bash
out=""; while [ $# -gt 0 ]; do [ "$1" = "-o" ] && out="$2"; shift; done
cat > /dev/null
[ -n "${FAIL:-}" ] && exit 3
printf 'Rapport\\n\\n%s\\n' "${REPORT:-**Verdict final : PROPRE**}" > "$out"
[ -n "${DIRTY:-}" ] && touch "$WORKTREE/stray.txt"
exit 0
'''


@unittest.skipUnless(shutil.which('bash') and shutil.which('git'), 'needs bash and git')
class CodexReviewTest(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.root = self.tmp / 'root'
        bin_dir = self.tmp / 'bin'
        sdk_bin = self.root / 'flutter-sdk-ref' / 'bin'
        for folder in (bin_dir, sdk_bin):
            folder.mkdir(parents=True)
        for path, text in ((bin_dir / 'cygpath', CYGPATH), (bin_dir / 'codex', CODEX),
                           (sdk_bin / 'flutter', FLUTTER)):
            path.write_text(text)
            path.chmod(0o755)
        self.head = subprocess.run(['git', '-C', str(REPO), 'rev-parse', 'HEAD'],
                                   capture_output=True, text=True, check=True).stdout.strip()
        self.worktree = self.root / 'wt-x'
        subprocess.run(['git', '-C', str(REPO), 'worktree', 'add', '-q', '--detach',
                        str(self.worktree), self.head], check=True)
        out = self.root / 'wt-x-out'
        out.mkdir()
        (out / 'consigne.txt').write_text('consigne\n')
        self.out = out
        self.env = dict(os.environ, PATH=f'{bin_dir}:{os.environ["PATH"]}',
                        REVIEW_ROOT=str(self.root), WORKTREE=str(self.worktree),
                        CODEX_LAUNCH_GAP='0')

    def tearDown(self):
        subprocess.run(['git', '-C', str(REPO), 'worktree', 'remove', '--force',
                        str(self.worktree)], capture_output=True)
        shutil.rmtree(self.tmp, ignore_errors=True)

    def run_script(self, *args, **env):
        args = args or ('wt-x', self.head[:7])
        result = subprocess.run(['bash', str(SCRIPT), *args], cwd=REPO, capture_output=True,
                                text=True, env=dict(self.env, **env))
        return result.returncode, result.stdout + result.stderr

    def test_clean_pass_exits_zero_with_four_reports(self):
        code, output = self.run_script()
        self.assertEqual(code, 0, output)
        self.assertIn('Codex pass OK: 4 reports', output)
        self.assertEqual(len(list(self.out.glob('*.md'))), 4)

    def test_profiles_cannot_be_chosen(self):
        code, output = self.run_script('wt-x', self.head[:7], 'pr-code-quality-reviewer')
        self.assertEqual(code, 1)
        self.assertIn('usage', output)

    def test_another_commit_is_refused(self):
        code, output = self.run_script('wt-x', '0000000')
        self.assertEqual(code, 1)
        self.assertIn('not on 0000000', output)

    def test_existing_report_is_not_overwritten(self):
        (self.out / 'pr-code-quality-reviewer.md').write_text('old')
        code, output = self.run_script()
        self.assertEqual(code, 1)
        self.assertIn('already exists', output)

    def test_codex_failure_fails_the_pass(self):
        code, output = self.run_script(FAIL='1')
        self.assertEqual(code, 1)
        self.assertIn('PASS NOT VALID', output)

    def test_verdict_must_be_one_exact_line(self):
        for report in ('Verdict final : BLOQUE', 'Verdict final : BLOQUÉ | PROPRE',
                       'Verdict final : BLOQUÉ\nVerdict final : PROPRE', 'Pas de verdict'):
            with self.subTest(report=report):
                for md in self.out.glob('*.md'):
                    md.unlink()
                code, output = self.run_script(REPORT=report)
                self.assertEqual(code, 1, output)
                self.assertIn('PASS NOT VALID', output)

    def test_blocked_verdict_is_a_valid_pass(self):
        code, output = self.run_script(REPORT='Verdict final : BLOQUÉ')
        self.assertEqual(code, 0, output)

    def test_changed_worktree_fails_the_pass(self):
        code, output = self.run_script(DIRTY='1')
        self.assertEqual(code, 1)
        self.assertIn('not clean', output)

    def test_missing_reference_sdk_is_refused(self):
        shutil.rmtree(self.root / 'flutter-sdk-ref')
        code, output = self.run_script()
        self.assertEqual(code, 1)
        self.assertIn('no reference SDK', output)

    def test_review_sdk_is_recopied_each_pass(self):
        stale = self.root / 'flutter-sdk' / 'planted.txt'
        stale.parent.mkdir(parents=True)
        stale.write_text('x')
        code, output = self.run_script()
        self.assertEqual(code, 0, output)
        self.assertFalse(stale.exists())


if __name__ == '__main__':
    unittest.main()
