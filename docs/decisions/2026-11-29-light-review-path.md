---
status: superseded
date: 2026-11-29
owners:
  - Thomas
supersedes:
  - 2026-11-22-pr-validation-convergence.md # partly: PRs eligible for the light path
  - 2026-11-28-review-corrections-and-cycles.md # partly: PRs eligible for the light path
---

# Decision — light path for documentation and deletion PRs

> **Historical.** This decision is superseded by the
> [review before GitHub](2026-12-01-review-before-github.md) of 1 December:
> the light path and the bot that checked it are removed. It no longer
> applies to any PR.

## Context

Cleaning up the repository before V1 is split into small PRs: documentation
moved or marked historical, mockups and review logs removed, dead Dart files
deleted. The general gate of [PR validation](../pr-validation.md) requires
four reviewers and two consecutive clean passes on the same commit. PR no. 2
did not converge in thirty passes (two cycles, the second closed after ten
passes). Applying that gate to every housekeeping PR costs a lot for a low
risk, which CI partly covers: analysis, tests, path policy and links of the
modified Markdown files only.

## Decision

On 29 November 2026, Thomas chooses a **light path** for PRs in which every
changed file is:

- documentation: `README.md`, `PROJECT_STATUS.md` or `TESTS.md` at the root,
  or a file under `docs/`. An addition or a change under `docs/` is eligible
  only for Markdown or an image (`.md`, `.png`, `.jpg`, `.jpeg`, `.gif`,
  `.webp`); other formats (HTML, SVG, scripts) are eligible only as
  deletions. Still excluded, deletions included and regardless of case:
  `docs/decisions/`, `docs/runbooks/`, `docs/nightly-e2e.md`,
  `docs/pr-validation.md`, any non-ASCII path, any agent instruction file
  wherever it is (any name starting with `agents`, `claude` or `gemini`,
  which also rules out neighbouring names out of caution), `CODEOWNERS`,
  `CNAME` and any path with a segment starting with `_` or `.` (Jekyll and
  Pages configuration);
- or a pure deletion under `lib/`, `test/` or `test_data/`. `patrol_test/`
  stays under the general gate, because its suites are wired by `tool/e2e/`
  without a check in PRs; so do the tests of the validity barrier of the
  seeded content (`test/seed/`, `test/unit/grammar/`,
  `test/integration/seed_starter_lists_test.dart`, see the seed-content
  skill), `test/fixtures/` and `test/helpers/`.

Such a PR needs **a single clean independent review** instead of four profiles
and two passes. The eight mandatory CI checks, resolved conversations, the
owner's status and the bot's approval remain required. The bot checks the
list of files itself; the PR does not declare its eligibility.

The single reviewer is `pr_product_contract_reviewer` for a PR that contains
only documentation, and `pr_correctness_tests_reviewer` as soon as a deletion
under `lib/`, `test/` or `test_data/` is present; it then also checks that
the modified documentation is true. The profile used is written in the proof,
and the bot refuses a profile that does not match the list of files. Whatever
its profile, it searches the whole repository (`git grep`), governance
documents included, for the links and paths that point to each deleted or
renamed file, and returns an Important if any remain; a reference in a
document excluded from the light path is first fixed by a PR through the
general gate. The ceiling of twenty reviews per cycle and the stop for a human
decision also apply; each non-clean review is cited in the PR body, outside
the proof comment; the bot does not check that ceiling, which rests on the
owner's attestation. The reviewer reads `AGENTS.md`, `PROJECT_STATUS.md` and
the reference documents in their base version (`origin/main`); their head
version is only the diff under review. It returns an Important for any change
to instructions about secrets, environment files, credentials or the release
build, whatever the file. These missions are written in the versioned profiles
`.codex/agents/pr-correctness-tests-reviewer.toml` and
`.codex/agents/pr-product-contract-reviewer.toml`.

This decision partly replaces the
[convergence decision of 22 November](2026-11-22-pr-validation-convergence.md)
and the [28 November decision on fixes and cycles](2026-11-28-review-corrections-and-cycles.md):
the rule of four verdicts on the same SHA and of two consecutive clean passes
no longer applies to PRs eligible for the light path. It stays whole for all
the others.

Any other change (code modified or added, configuration, CI, tooling,
migrations, seeded content, agent profiles, governance) follows the general
gate.

## Consequences

- `tool/approve_validated_pr.py` (deleted on 1 December 2026, see [the review before GitHub](2026-12-01-review-before-github.md)) accepts a `ponderin-light-review` proof
  attested by a `light-v1:` status and refuses any PR with a file outside the
  scope.
- A housekeeping PR that must also change a line of code (an import, a route)
  is not eligible: split it, or go through the general gate.
- This PR, which changes the gate's tooling, itself follows the general gate.
- Accepted risk: deleting a test under `test/` breaks CI only if a workflow
  cites it or if coverage drops below its floor. The correctness and tests
  reviewer must therefore confirm, for each deleted test, that the covered
  behaviour disappeared with the deleted code or stays covered elsewhere;
  otherwise it returns an Important finding.
- Accepted risk: documents under `docs/` that the reviewer profiles or the
  skills cite as references (non-exhaustive list: `PROJECT_STATUS.md`,
  `README.md`, `docs/README.md`, `docs/tests/writing-tests.md`,
  `docs/seed-content-authoring.md`, `docs/content-roadmap.md`) stay eligible.
  A light PR that changes them therefore changes the future review criteria;
  the single reviewer, whatever its profile, reports it as Important if it
  sees a rule change rather than a factual update.
- Accepted risk: the CI documentation guard only re-reads the modified
  Markdown files; an incoming link to a deleted or renamed file, from an
  unchanged document, breaks no check. Only the single reviewer's search
  catches it.

## References

- [Pull request validation](../pr-validation.md)
- [Review convergence](2026-11-22-pr-validation-convergence.md)
- [Review fixes and cycles](2026-11-28-review-corrections-and-cycles.md)
- `tool/approve_validated_pr.py`, `tool/test_approve_validated_pr.py` (deleted on 1 December 2026, see [the review before GitHub](2026-12-01-review-before-github.md))
