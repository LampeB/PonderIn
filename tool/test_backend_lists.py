"""Backend lists of docs/tests/backend-inventory.md that CI keeps complete.

- Every file of supabase/migrations/ is replayed by the PostgreSQL step of
  .github/workflows/pr-validation.yml, exactly once.
- Every SQL function that the app, an Edge function or an E2E tool calls is
  named by at least one test of supabase/tests/ (fixtures excluded).
- Every SQL test file of supabase/tests/ that asserts something runs in CI.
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
        for name in (re.findall(r"""\.rpc\(\s*['"]([a-z_0-9]+)['"]""", text)
                     + re.findall(r'rpc/([a-z_0-9]+)', text)):
            called.setdefault(name, set()).add(source.relative_to(ROOT).as_posix())
    return called


class BackendListsTest(unittest.TestCase):
    def test_every_migration_is_replayed_once(self):
        replayed = replayed_migrations()
        self.assertEqual(len(replayed), len(set(replayed)),
                         'a migration is replayed twice')
        on_disk = sorted(p.stem for p in MIGRATIONS.glob('*.sql'))
        self.assertEqual(sorted(replayed), on_disk,
                         'supabase/migrations/ and the CI replay differ')

    def test_every_called_sql_function_has_a_test(self):
        called = called_sql_functions()
        self.assertIn('record_study_day', called, 'the scan found no app call')
        tests = ' '.join(p.read_text(encoding='utf-8') for p in TESTS.iterdir()
                         if p.is_file())
        missing = {name: sorted(callers) for name, callers in called.items()
                   if not re.search(rf'\b{name}\b', tests)}
        self.assertEqual(missing, {}, 'SQL functions called without a test')

    def test_every_sql_assertion_file_runs_in_ci(self):
        text = workflow_text()
        run = set(re.findall(r'supabase/tests/([a-z0-9_]+)\.sql', text))
        for loop in re.findall(r'for test in ([^;]+); do', text):
            run.update(loop.split())
        on_disk = {p.stem for p in TESTS.glob('*.sql')}
        self.assertEqual(sorted(on_disk - run), [],
                         'SQL test files that CI never runs')


if __name__ == '__main__':
    unittest.main()
