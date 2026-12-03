"""Backend lists of docs/tests/backend-inventory.md that CI keeps complete.

- Every file of supabase/migrations/ is replayed by the PostgreSQL step of
  .github/workflows/pr-validation.yml, exactly once.
- Every SQL function that the app, an Edge function or an E2E tool calls is
  called (`name(`, outside a comment) by at least one test file that CI runs
  (fixtures and the bootstrap excluded).
- Every file at the root of supabase/tests/ runs in CI.
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WORKFLOW = ROOT / '.github' / 'workflows' / 'pr-validation.yml'
MIGRATIONS = ROOT / 'supabase' / 'migrations'
TESTS = ROOT / 'supabase' / 'tests'


def workflow_text():
    return WORKFLOW.read_text(encoding='utf-8')


def replayed_migrations():
    names = []
    for loop in re.findall(r'for migration in ([^;]+); do', workflow_text()):
        names.extend(loop.split())
    return names


# `.rpc('name'` and `.rpc<T>('name'` in Dart, `rpc/name` in REST calls.
RPC_CALL = re.compile(r"""\.rpc(?:<[^()'";]*>)?\(\s*['"]([a-z_0-9$]+)""")
RPC_PATH = re.compile(r'rpc/([a-z_0-9]+)')
# Every `.rpc(` call, literal name or not: a name the scan cannot read fails.
ANY_RPC_CALL = re.compile(r'\.rpc(?:<[^()\'";]*>)?\(')
# Names built at run time, with every value they take.
INTERPOLATED = {
    # lib/data/datasources/remote/vocabulary_remote_datasource.dart, _fetchChanged
    'vocabulary_pull_changed_$kind': ['vocabulary_pull_changed_lists',
                                      'vocabulary_pull_changed_progress'],
}


def rpc_names(text):
    if len(ANY_RPC_CALL.findall(text)) != len(RPC_CALL.findall(text)):
        raise AssertionError('an .rpc( call without a literal function name')
    names = []
    for name in RPC_CALL.findall(text) + RPC_PATH.findall(text):
        if '$' in name and name not in INTERPOLATED:
            raise AssertionError(f'unknown interpolated SQL function {name}')
        names.extend(INTERPOLATED.get(name, [name]))
    return names


def called_sql_functions():
    sources = [*(ROOT / 'lib').rglob('*.dart'),
               *(ROOT / 'patrol_test').rglob('*.dart'),
               *(p for p in (ROOT / 'supabase' / 'functions').rglob('*.ts')
                 if not p.name.endswith('_test.ts')),
               *(p for p in (ROOT / 'tool').rglob('*')
                 if p.suffix in {'.py', '.mjs', '.ps1'}
                 and not p.name.startswith('test_'))]
    called = {}
    for source in sources:
        text = source.read_text(encoding='utf-8', errors='replace')
        for name in rpc_names(text):
            called.setdefault(name, set()).add(source.relative_to(ROOT).as_posix())
    return called


def ci_test_files():
    """The files of supabase/tests/ that the CI workflow runs."""
    text = '\n'.join(line for line in workflow_text().splitlines()
                     if not line.lstrip().startswith('#'))
    run = set(re.findall(
        r'(?:psql\b[^\n]*-f|bash|python3) "?supabase/tests/([a-z0-9_]+\.(?:sql|sh|py))',
        text))
    for loop in re.findall(r'for (?:test|suite) in ([^;]+); do', text):
        run.update(f'{name}.sql' for name in loop.split())
    return run


def without_comments(text):
    """SQL, shell and Python test text without its comments."""
    return re.sub(r'(--|#)[^\n]*', '', text)


class BackendListsTest(unittest.TestCase):
    def test_every_migration_is_replayed_once(self):
        replayed = replayed_migrations()
        self.assertEqual(len(replayed), len(set(replayed)),
                         'a migration is replayed twice')
        on_disk = sorted(p.stem for p in MIGRATIONS.glob('*.sql'))
        self.assertEqual(sorted(replayed), on_disk,
                         'supabase/migrations/ and the CI replay differ')

    def test_the_scan_reads_every_call_form(self):
        self.assertEqual(rpc_names("""
            _client.rpc('plain', params: {});
            _client.rpc<void>('typed');
            _client.rpc<List<Map<String, dynamic>>>(
              'nested',
            );
            fetch(`${url}/rest/v1/rpc/rest_call`);
        """), ['plain', 'typed', 'nested', 'rest_call'])
        with self.assertRaises(AssertionError):
            rpc_names("_client.rpc<void>('pull_$other')")
        with self.assertRaises(AssertionError):
            rpc_names('_client.rpc(kFunctionName)')
        self.assertNotRegex(without_comments('-- calls my_fn(1)\n# my_fn(2)'),
                            r'\bmy_fn\s*\(')
        called = called_sql_functions()
        for name in ('record_study_day', 'send_friend_request',
                     'vocabulary_purge_ack', 'vocabulary_pull_changed_lists',
                     'consume_provider_quota', 'enroll_e2e_account'):
            self.assertIn(name, called)

    def test_every_called_sql_function_has_a_test(self):
        called = called_sql_functions()
        # Only files that CI runs count, and not the bootstrap.
        tests = ' '.join(without_comments((TESTS / name).read_text(encoding='utf-8'))
                         for name in sorted(ci_test_files())
                         if name != 'security_bootstrap.sql')
        missing = {name: sorted(callers) for name, callers in called.items()
                   if not re.search(rf'\b{name}\s*\(', tests)}
        self.assertEqual(missing, {}, 'SQL functions called without a test')

    def test_every_test_file_runs_in_ci(self):
        on_disk = {p.name for p in TESTS.iterdir() if p.is_file()}
        self.assertEqual(sorted(on_disk - ci_test_files()), [],
                         'SQL test files that CI never runs')


if __name__ == '__main__':
    unittest.main()
