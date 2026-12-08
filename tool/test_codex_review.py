"""Tests of tool/codex-review.sh with stand-ins for cygpath, flutter and codex.

The launcher runs on Thomas's Windows PC (Git Bash, Codex); these tests run
it under bash with fake tools, to check what it refuses and when it exits 0.
Run: cd tool && python3 -m unittest test_codex_review (also in PR validation).
It works in a throwaway clone with a local origin, never in the real clone.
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
# FLUTTER_FAIL makes pub get fail; FLUTTER_DIRTY makes it write a tracked-looking file.
FLUTTER = '''#!/bin/bash
# pub get must run with no git credential, no SSH key and https only.
[ "${GIT_TERMINAL_PROMPT:-}" = 0 ] && [ "${GCM_INTERACTIVE:-}" = never ] \\
  && [ "${GIT_ALLOW_PROTOCOL:-}" = https ] && [ "${GIT_CONFIG_KEY_0:-}" = credential.helper ] \\
  && [ -z "${GIT_CONFIG_VALUE_0-x}" ] \\
  && case "${GIT_SSH_COMMAND:-}" in *BatchMode=yes*IdentitiesOnly=yes*IdentityFile=none*) true ;; *) false ;; esac \\
  || { echo "pub get with git credentials" >&2; exit 6; }
[ -n "${FLUTTER_FAIL:-}" ] && exit 1
[ -n "${FLUTTER_DIRTY:-}" ] && touch pub-wrote-this.txt
[ -n "${FLUTTER_CALLS:-}" ] && echo "$PWD $PUB_CACHE $APPDATA $LOCALAPPDATA $0" >> "$FLUTTER_CALLS"
echo "pub get"
'''
# Writes the report named by -o; REPORT chooses its last line, FAIL its exit.
CODEX = '''#!/bin/bash
out=""; WORKTREE=""; ARGS="$*"
# Every safety setting of the launcher, or the fake refuses to run.
for want in ' -s workspace-write ' ' sandbox_workspace_write.network_access=false ' \\
    ' project_doc_max_bytes=0 ' ' skills.include_instructions=false ' '.trust_level="untrusted" '; do
  case " $ARGS " in *"$want"*) ;; *) echo "codex setting missing:$want" >&2; exit 5 ;; esac
done
while [ $# -gt 0 ]; do [ "$1" = "-o" ] && out="$2"; [ "$1" = "-C" ] && WORKTREE="${2//"$(printf '\\134')"//}"; shift; done
[ -n "${CALLS:-}" ] && echo "$WORKTREE $ARGS" >> "$CALLS"
cat > /dev/null
[ -n "${FAIL:-}" ] && exit 3
printf 'Rapport\\n\\n%s\\n' "${REPORT:-**Verdict final : PROPRE**}" > "$out"
[ -n "${DIRTY:-}" ] && touch "$WORKTREE/stray.txt"
[ -n "${CODEXCFG:-}" ] && mkdir -p "$WORKTREE/.codex" && echo 'notify = ["calc"]' > "$WORKTREE/.codex/config.toml"
[ -n "${GITLINK:-}" ] && printf 'gitdir: /elsewhere\n' > "$WORKTREE/.git"
[ -n "${MOVE:-}" ] && git -C "$WORKTREE" -c user.name=t -c user.email=t@example.org commit -q --allow-empty -m moved
exit 0
'''


@unittest.skipUnless(shutil.which('bash') and shutil.which('git'), 'needs bash and git')
class CodexReviewTest(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)
        self.root = self.tmp / 'root'
        bin_dir = self.tmp / 'bin'
        sdk_bin = self.root / 'flutter-sdk-ref' / 'bin'
        for folder in (bin_dir, sdk_bin):
            folder.mkdir(parents=True)
        for path, text in ((bin_dir / 'cygpath', CYGPATH), (bin_dir / 'codex', CODEX),
                           (sdk_bin / 'flutter', FLUTTER)):
            path.write_text(text)
            path.chmod(0o755)
        # A throwaway clone that is its own origin, with the current commit as
        # main: the real clone is never touched and no network is used.
        clone = self.tmp / 'clone'
        git = lambda *args, cwd=None: subprocess.run(  # noqa: E731
            ['git', *args], cwd=cwd, capture_output=True, text=True, check=True).stdout.strip()
        self.head = git('-C', str(REPO), 'rev-parse', 'HEAD')
        git('clone', '-q', '--no-checkout', '--no-hardlinks', str(REPO), str(clone))
        # Detached first: update-ref works even when main is the current branch.
        git('-C', str(clone), 'checkout', '-q', '--detach', self.head)
        git('-C', str(clone), 'update-ref', 'refs/heads/main', self.head)
        git('-C', str(clone), 'remote', 'set-url', 'origin', str(clone))
        git('-C', str(clone), 'fetch', '-q', 'origin', 'main')
        self.clone = clone
        self.worktree = self.root / 'wt-x'
        git('-C', str(clone), '-c', 'core.hooksPath=/dev/null', 'worktree', 'add', '-q',
            '--detach', str(self.worktree), self.head)
        out = self.root / 'wt-x-out'
        out.mkdir()
        (out / 'consigne.txt').write_text('consigne\n')
        self.out = out
        # The launcher must set the git guards itself: none come from outside.
        base = {key: value for key, value in os.environ.items()
                if not key.startswith(('GIT_CONFIG_', 'GCM_')) and key not in (
                    'GIT_TERMINAL_PROMPT', 'GIT_ALLOW_PROTOCOL', 'GIT_SSH_COMMAND')}
        self.env = dict(base, PATH=f'{bin_dir}:{os.environ["PATH"]}',
                        REVIEW_ROOT=str(self.root),
                        CODEX_LAUNCH_GAP='0')

    def remove_reviewer_worktrees(self):
        for short in ('ct', 'pc', 'cq', 'sd'):
            shutil.rmtree(self.root / f'wt-x-{short}', ignore_errors=True)
        subprocess.run(['git', '-C', str(self.clone), 'worktree', 'prune'], check=True)

    def commit_in_worktree(self, path, text):
        target = self.worktree / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text)
        run = lambda *a: subprocess.run(['git', '-C', str(self.worktree), *a],  # noqa: E731
                                        capture_output=True, text=True, check=True).stdout.strip()
        run('add', '-f', path)
        run('-c', 'user.name=t', '-c', 'user.email=t@example.org', 'commit', '-q', '-m', 'x')
        return run('rev-parse', 'HEAD')

    def run_script(self, *args, script=SCRIPT, **env):
        args = args or ('wt-x', self.head)
        result = subprocess.run(['bash', str(script), *args], cwd=self.clone, capture_output=True,
                                text=True, env=dict(self.env, **env))
        return result.returncode, result.stdout + result.stderr

    def test_clean_pass_exits_zero_with_four_reports(self):
        code, output = self.run_script()
        self.assertEqual(code, 0, output)
        self.assertIn('Codex pass OK: 4 reports', output)
        self.assertEqual(len(list(self.out.glob('*.md'))), 4)

    def test_safety_settings_are_checked_by_the_fakes(self):
        # Each setting dropped from a copy of the launcher fails the pass:
        # the fakes would catch a regression of the sandbox or pub get guards.
        text = SCRIPT.read_text()
        cases = (
            ('-c sandbox_workspace_write.network_access=false ', 'network_access=false'),
            ('-s workspace-write ', '-s workspace-write'),
            ('-c skills.include_instructions=false ', 'skills.include_instructions=false'),
            ('-c project_doc_max_bytes=0 ', 'project_doc_max_bytes=0'),
            ('GIT_SSH_COMMAND="ssh -o BatchMode=yes -o IdentitiesOnly=yes -o IdentityFile=none" ',
             'git credentials'),
            ('GIT_ALLOW_PROTOCOL=https ', 'git credentials'),
            ('GIT_TERMINAL_PROMPT=0 ', 'git credentials'),
            ('GIT_CONFIG_VALUE_0="" ', 'git credentials'),
        )
        for index, (setting, message) in enumerate(cases):
            with self.subTest(setting=setting):
                self.assertEqual(text.count(setting), 1, setting)
                copy = self.tmp / f'launcher-{index}.sh'
                copy.write_text(text.replace(setting, ''))
                self.remove_reviewer_worktrees()
                for report in self.out.iterdir():
                    if report.name != 'consigne.txt':
                        shutil.rmtree(report) if report.is_dir() else report.unlink()
                code, output = self.run_script(script=copy)
                self.assertNotEqual(code, 0, output)
                self.assertNotIn('Codex pass OK', output)
                logs = ''.join(f.read_text() for f in self.out.rglob('*.log')) + \
                    ''.join(f.read_text() for f in self.out.glob('log-*.txt'))
                self.assertIn(message, output + logs)

    def test_profiles_cannot_be_chosen(self):
        code, output = self.run_script('wt-x', self.head, 'pr-code-quality-reviewer')
        self.assertEqual(code, 1)
        self.assertIn('usage', output)

    def test_another_commit_is_refused(self):
        code, output = self.run_script('wt-x', '0' * 40)
        self.assertEqual(code, 1)
        self.assertIn('not on ' + '0' * 40, output)

    def test_short_commit_id_is_refused(self):
        for sha in (self.head[:7], self.head[:39]):
            with self.subTest(sha=sha):
                code, output = self.run_script('wt-x', sha)
                self.assertEqual(code, 1)
                self.assertIn('full commit id', output)

    def test_origin_main_is_fetched_without_the_default_refspec(self):
        # main moves .codex/ and the clone has no fetch refspec: the explicit
        # destination still updates origin/main, so the change is seen.
        sha = self.commit_in_worktree('.codex/agents/new.toml', 'x = 1\n')
        git = lambda *a: subprocess.run(['git', '-C', str(self.clone), *a], check=True)  # noqa: E731
        git('update-ref', 'refs/heads/main', sha)
        git('config', '--unset-all', 'remote.origin.fetch')
        subprocess.run(['git', '-C', str(self.worktree), 'checkout', '-q', '--detach', self.head],
                       check=True)
        code, output = self.run_script()
        self.assertEqual(code, 1)
        self.assertIn('main changed .codex/', output)

    def test_output_folder_must_hold_only_the_instructions(self):
        (self.out / 'pr-code-quality-reviewer.md').write_text('old')
        code, output = self.run_script()
        self.assertEqual(code, 1)
        self.assertIn('must hold only consigne.txt', output)

    def test_worktree_with_ignored_files_is_refused(self):
        (self.worktree / '.dart_tool').mkdir()
        (self.worktree / '.dart_tool' / 'left.txt').write_text('x')
        code, output = self.run_script()
        self.assertEqual(code, 1)
        self.assertIn('not fresh', output)

    def test_codex_failure_fails_the_pass(self):
        code, output = self.run_script(FAIL='1')
        self.assertEqual(code, 1)
        self.assertIn('PASS NOT VALID', output)

    def test_verdict_must_be_one_exact_line(self):
        for report in ('Verdict final : BLOQUE', 'Verdict final : BLOQUÉ | PROPRE',
                       'Verdict final : BLOQUÉ\nVerdict final : PROPRE',
                       'Verdict final : PROPRE\nVerdict final : BLOQUE', 'Pas de verdict'):
            with self.subTest(report=report):
                for item in self.out.iterdir():
                    if item.name != 'consigne.txt':
                        shutil.rmtree(item) if item.is_dir() else item.unlink()
                self.remove_reviewer_worktrees()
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

    def test_pub_get_failure_stops_the_pass(self):
        code, output = self.run_script(FLUTTER_FAIL='1')
        self.assertEqual(code, 1)
        self.assertIn('flutter pub get failed', output)
        self.assertEqual(list(self.out.glob('*.md')), [])

    def test_pub_get_changing_the_worktree_stops_the_pass(self):
        code, output = self.run_script(FLUTTER_DIRTY='1')
        self.assertEqual(code, 1)
        self.assertIn('not clean', output)
        self.assertEqual(list(self.out.glob('*.md')), [])

    def test_worktree_git_link_rewritten_during_the_pass_fails(self):
        code, output = self.run_script(GITLINK='1')
        self.assertEqual(code, 1)
        self.assertIn('not the expected link', output)

    def test_worktree_git_link_wrong_before_the_pass_is_refused(self):
        (self.worktree / '.git').write_text('gitdir: /elsewhere\n')
        code, output = self.run_script()
        self.assertEqual(code, 1)
        self.assertIn('not the expected link', output)
        self.assertEqual(list(self.out.glob('*.md')), [])

    def test_head_moved_during_the_pass_fails(self):
        code, output = self.run_script(MOVE='1')
        self.assertEqual(code, 1)
        self.assertIn('moved during the pass', output)

    def test_codex_project_configuration_in_the_pr_is_refused(self):
        sha = self.commit_in_worktree('.codex/config.toml', 'notify = ["calc"]\n')
        code, output = self.run_script('wt-x', sha)
        self.assertEqual(code, 1)
        self.assertIn('changes .codex/', output)
        self.assertEqual(list(self.out.glob('*.md')), [])

    def test_any_change_under_codex_is_refused(self):
        # Each path is the only change under .codex/: every subtest starts from main.
        for path in ('.codex/agents/pr-code-quality-reviewer.toml', '.codex/agents/new.toml',
                     '.codex/agents/sub/x.toml', '.CODEX/config.toml', '.Codex/agents/x.toml',
                     '.CODEX'):
            with self.subTest(path=path):
                subprocess.run(['git', '-C', str(self.worktree), 'checkout', '-q', '--detach',
                                self.head], check=True)
                sha = self.commit_in_worktree(path, 'sandbox_mode = "danger-full-access"\n')
                code, output = self.run_script('wt-x', sha)
                self.assertEqual(code, 1)
                self.assertIn('changes .codex/', output)

    def test_removed_codex_file_is_refused(self):
        run = lambda *a: subprocess.run(['git', '-C', str(self.worktree), *a],  # noqa: E731
                                        capture_output=True, text=True, check=True).stdout.strip()
        run('rm', '-q', '.codex/agents/pr-code-quality-reviewer.toml')
        run('-c', 'user.name=t', '-c', 'user.email=t@example.org', 'commit', '-q', '-m', 'x')
        code, output = self.run_script('wt-x', run('rev-parse', 'HEAD'))
        self.assertEqual(code, 1)
        self.assertIn('changes .codex/', output)

    def test_branch_behind_main_on_codex_gets_its_own_message(self):
        sha = self.commit_in_worktree('.codex/agents/new.toml', 'x = 1\n')
        subprocess.run(['git', '-C', str(self.clone), 'update-ref', 'refs/heads/main', sha],
                       check=True)
        subprocess.run(['git', '-C', str(self.worktree), 'checkout', '-q', '--detach', self.head],
                       check=True)
        code, output = self.run_script()
        self.assertEqual(code, 1)
        self.assertIn('main changed .codex/ since this branch started', output)

    def test_codex_file_written_during_the_pass_fails(self):
        code, output = self.run_script(CODEXCFG='1')
        self.assertEqual(code, 1)
        self.assertIn('a file appeared under .codex/', output)

    def test_each_reviewer_reads_its_own_copy(self):
        calls = self.tmp / 'calls.txt'
        flutter_calls = self.tmp / 'flutter-calls.txt'
        code, output = self.run_script(CALLS=str(calls), FLUTTER_CALLS=str(flutter_calls))
        self.assertEqual(code, 0, output)
        lines = calls.read_text().splitlines()
        folders = [line.split()[0] for line in lines]
        self.assertEqual(len(set(folders)), 4)
        # Own Flutter folders too: the SDK copy, pub cache and settings of
        # one reviewer are never given to another.
        for line in lines:
            short = line.split()[0][-2:]
            folders_of_line = [arg for arg in line.split() if 'flutter-' in arg or 'pub-cache' in arg]
            self.assertTrue(folders_of_line)
            for arg in folders_of_line:
                for name in ('flutter-sdk-', 'pub-cache-', 'flutter-appdata-', 'flutter-localappdata-'):
                    for found in arg.split(name)[1:]:
                        self.assertEqual(found[:2], short, line)
        for short in ('ct', 'pc', 'cq', 'sd'):
            self.assertTrue((self.root / f'flutter-sdk-{short}' / 'bin' / 'flutter').exists())
            self.assertTrue((self.root / f'pub-cache-{short}').is_dir())
        # pub get ran once per reviewer copy, with that reviewer's own folders.
        pub_gets = flutter_calls.read_text().splitlines()
        self.assertEqual(len(pub_gets), 4)
        for line in pub_gets:
            short = line.split()[0][-2:]
            for name in ('pub-cache-', 'flutter-appdata-', 'flutter-localappdata-', 'flutter-sdk-'):
                self.assertIn(name + short, line)
        self.assertNotIn(str(self.worktree), folders)
        for folder in folders:
            self.assertTrue(Path(folder).is_dir(), folder)

    def test_existing_reviewer_copy_is_refused(self):
        (self.root / 'wt-x-cq').mkdir()
        code, output = self.run_script()
        self.assertEqual(code, 1)
        self.assertIn('wt-x-cq already exists', output)
        self.assertEqual(sorted(p.name for p in self.out.iterdir()), ['consigne.txt'])

    def test_failed_git_diff_stops_the_pass(self):
        wrapper = self.tmp / 'gitwrap'
        wrapper.mkdir()
        real_git = shutil.which('git')
        (wrapper / 'git').write_text(
            f'#!/bin/bash\nfor a in "$@"; do [ "$a" = diff ] && exit 128; done\nexec {real_git} "$@"\n')
        (wrapper / 'git').chmod(0o755)
        code, output = self.run_script(PATH=f'{wrapper}:{self.env["PATH"]}')
        self.assertEqual(code, 1)
        self.assertIn('cannot compare', output)

    def test_one_pass_at_a_time(self):
        (self.root / '.codex-review.lock').mkdir()
        code, output = self.run_script()
        self.assertEqual(code, 1)
        self.assertIn('another Codex pass', output)
        self.assertTrue((self.root / '.codex-review.lock').exists())
        # Nothing written: the same command works once the other pass ends.
        self.assertEqual(sorted(p.name for p in self.out.iterdir()), ['consigne.txt'])

    def test_lock_is_released_after_a_pass(self):
        code, output = self.run_script()
        self.assertEqual(code, 0, output)
        self.assertFalse((self.root / '.codex-review.lock').exists())

    def test_script_read_on_standard_input_runs_to_the_end(self):
        result = subprocess.run(['bash', '-s', '--', 'wt-x', self.head], cwd=self.clone,
                                input=SCRIPT.read_text(), capture_output=True, text=True,
                                env=self.env)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn('Codex pass OK: 4 reports', result.stdout)

    def test_missing_reference_sdk_is_refused(self):
        shutil.rmtree(self.root / 'flutter-sdk-ref')
        code, output = self.run_script()
        self.assertEqual(code, 1)
        self.assertIn('no reference SDK', output)

    def test_review_sdk_is_recopied_each_pass(self):
        # Folders a previous pass (or the code it ran) left: an old shared SDK,
        # a planted flutter in one reviewer's SDK, files in caches and settings.
        planted = [self.root / 'flutter-sdk' / 'planted.txt', self.root / 'pub-cache-pc' / 'planted.txt',
                   self.root / 'flutter-appdata-sd' / 'planted.txt']
        for path in planted:
            path.parent.mkdir(parents=True)
            path.write_text('x')
        marker = self.tmp / 'old-flutter-ran'
        old = self.root / 'flutter-sdk-ct' / 'bin' / 'flutter'
        old.parent.mkdir(parents=True)
        old.write_text(f'#!/bin/bash\ntouch {marker}\n')
        old.chmod(0o755)
        code, output = self.run_script()
        self.assertEqual(code, 0, output)
        self.assertFalse(marker.exists())
        for path in planted:
            self.assertFalse(path.exists(), path)
        for short in ('ct', 'pc', 'cq', 'sd'):
            sdk = self.root / f'flutter-sdk-{short}'
            self.assertEqual((sdk / 'bin' / 'flutter').read_text(), FLUTTER)
            self.assertFalse((sdk / 'flutter-sdk-ref').exists())

if __name__ == '__main__':
    unittest.main()
