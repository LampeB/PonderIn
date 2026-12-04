#!/usr/bin/env python3
"""Enforce the statement coverage floor of the project's PL/pgSQL functions.

Runs after the SQL suites of `.github/workflows/pr-validation.yml`, on a
PostgreSQL started with `shared_preload_libraries=plpgsql_check` and
`plpgsql_check.profiler=on`, so the profiler keeps every statement the suites
executed, across all their connections.

Scope: every PL/pgSQL function of the project's schemas (not `auth` nor
`storage`, which the test bootstrap imitates, nor extension functions). A
function is identified by its signature and its source: the same function
replayed in several test databases (fresh, upgraded from 012, 015 and 017,
and built by the E2E activation bundle) counts once, and a statement counts as covered if any database ran it.
SQL-language functions are outside the profiler; tool/test_backend_lists.py
checks that each one the app calls has a test.

Floors (docs/tests/writing-tests.md §1.1): 90 % of statements for all the
functions together and for each function.
"""
import json
import os
import subprocess
import sys

FLOOR = 90.0
# The databases that the SQL step of the workflow creates: every one named
# ponderin_*_test (fresh, upgraded and activation bundle).
DATABASES = "SELECT datname FROM pg_database WHERE datname LIKE 'ponderin\\_%\\_test' ORDER BY 1"
STATEMENTS = r"""
CREATE EXTENSION IF NOT EXISTS plpgsql_check;
SELECT coalesce(json_agg(json_build_object(
  'function', p.oid::regprocedure::text, 'source', md5(p.prosrc),
  'statement', s.stmtid, 'executed', s.exec_stmts > 0)), '[]')
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
JOIN pg_language l ON l.oid = p.prolang
CROSS JOIN LATERAL plpgsql_profiler_function_statements_tb(p.oid) s
WHERE l.lanname = 'plpgsql'
  AND n.nspname NOT IN ('auth', 'storage', 'information_schema')
  AND n.nspname NOT LIKE 'pg\_%'
  AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid = 'pg_proc'::regclass
                  AND d.objid = p.oid AND d.deptype = 'e')
  -- The block that wraps the whole body is not a statement of its own.
  AND s.parent_stmtid IS NOT NULL;
"""


def statements(database: str) -> list[dict]:
    out = subprocess.run(
        ['psql', '-d', database, '-XqAt', '-v', 'ON_ERROR_STOP=1', '-c', STATEMENTS],
        check=True, capture_output=True, text=True).stdout
    return json.loads(out.strip().splitlines()[-1])


def percent(covered: int, total: int) -> float:
    return 100.0 * covered / total if total else 100.0


def main() -> int:
    databases = subprocess.run(
        ['psql', '-d', 'postgres', '-XqAt', '-v', 'ON_ERROR_STOP=1', '-c', DATABASES],
        check=True, capture_output=True, text=True).stdout.split()
    if 'ponderin_security_test' not in databases:
        print(f'The SQL suites did not run: databases found {databases}')
        return 1
    profiler = subprocess.run(
        ['psql', '-d', 'postgres', '-XqAt', '-c', 'SHOW plpgsql_check.profiler'],
        check=True, capture_output=True, text=True).stdout.strip()
    if profiler != 'on':
        print('plpgsql_check.profiler is not on: start PostgreSQL with '
              'shared_preload_libraries=plpgsql_check and the profiler on.')
        return 1
    # {(function, source): {statement: executed}}
    functions: dict[tuple[str, str], dict[int, bool]] = {}
    for database in databases:
        for row in statements(database):
            seen = functions.setdefault((row['function'], row['source']), {})
            seen[row['statement']] = seen.get(row['statement'], False) or row['executed']
    if not functions:
        print('No PL/pgSQL function found: did the SQL suites run?')
        return 1

    failures: list[str] = []
    rows: list[str] = []
    covered = sum(sum(s.values()) for s in functions.values())
    total = sum(len(s) for s in functions.values())
    value = percent(covered, total)
    rows.append(f'| all {len(functions)} functions ({len(databases)} databases) | {covered}/{total} | '
                f'{value:.1f} % | {FLOOR:.1f} % |')
    if value < FLOOR:
        failures.append(f'all functions: {value:.1f} % of statements, floor {FLOOR:.1f} %')
    names = [name for name, _ in functions]
    for (name, source), seen in sorted(functions.items(),
                                       key=lambda item: percent(sum(item[1].values()), len(item[1]))):
        value = percent(sum(seen.values()), len(seen))
        label = name if names.count(name) == 1 else f'{name} ({source[:7]})'
        rows.append(f'| `{label}` | {sum(seen.values())}/{len(seen)} | '
                    f'{value:.1f} % | {FLOOR:.1f} % |')
        if value < FLOOR:
            failures.append(f'{label}: {value:.1f} % of statements, floor {FLOOR:.1f} %')

    summary = '\n'.join([
        '### PL/pgSQL coverage (statements)', '',
        '| Scope | Statements | Coverage | Floor |', '|---|---|---|---|', *rows, '',
        *(f'- ❌ {failure}' for failure in failures),
    ]) + '\n'
    print(summary)
    if os.environ.get('GITHUB_STEP_SUMMARY'):
        with open(os.environ['GITHUB_STEP_SUMMARY'], 'a', encoding='utf-8') as out:
            out.write(summary)
    return 1 if failures else 0


if __name__ == '__main__':
    sys.exit(main())
