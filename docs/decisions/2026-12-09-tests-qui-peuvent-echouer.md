---
status: accepted
date: 2026-12-09
owners: [Thomas]
supersedes: []
---

# Decision — a CI check refuses Dart tests that cannot fail

## Context

The survey of 9 December 2026 found 8 Flutter tests out of 1,593 that proved
nothing or almost nothing, including an `expect(true, true)` and two tests
without any check. [PR 118](https://github.com/LampeB/PonderIn/pull/118)
removed or strengthened them. Nothing prevented reintroducing some. On
9 December, Thomas chose a CI rule in a separate PR.

## Decision

`tool/check_empty_tests.py` runs on every PR (job `PR / Flutter quality`) on
`test/` and `patrol_test/`. It fails in two cases:

- a test (`test`, `testWidgets`, `patrolTest`, `isolatedPatrolTest`) calls no
  check (`expect`, `expectLater`, `expectAsync…`, `verify…`, `fail`, a Patrol
  wait, or a helper function whose body contains one), which covers empty
  tests. A matcher alone (`throwsA` outside `expect`) does not count, nor does
  a local function that the test or the helper does not call; a body given by
  its name (`test('x', helper)`), or a function passed by its name
  (`cases.forEach(helper)`, `run(onDone: helper)`, `map(helper<String>)`), is
  read as a call of `helper`;
- a file in these folders, test or helper, even in code that never runs,
  contains a check that is always true: `expect(true, …)`, `expect(false, …)`,
  `expect(null, …)`, or `expect(x, x)` when `x` calls nothing (parentheses
  around a value change nothing).

No list of exceptions. A test that does not pass gets a real check or goes
away.

## Consequences

- On `main` on 9 December (after PR 118), no test is flagged. On the commit
  before (`183d3e1`), the check finds the three cases of the survey that had
  no check or were always true.
- The script reads Dart through patterns and bracket matching, not with the
  Dart analyser: a rare form it cannot read gives a false alarm (rewrite the
  test in a common form) or goes unnoticed (left to review).
- Accepted limits, to avoid false alarms: a helper function is recognised by
  its name alone; a test that only checks a fake object, or a value of no
  interest (`isNotNull` on a field that is never null), is not caught and is
  left to review; a check inside an anonymous closure passed to another
  function counts, whether that function runs it or not.
- Deno, SQL and Python tests are not concerned (0 cases in the survey).

## References

- Rule: [writing tests §1.4](../tests/writing-tests.md#14-rules).
- Script and tests: `tool/check_empty_tests.py`, `tool/test_check_empty_tests.py`.
