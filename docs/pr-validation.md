# Pull request validation

This specification defines the mandatory gate before any merge into `main`.
Mechanical checks (CI) remain the source of truth for everything
deterministic; agent reviewers look for the judgement defects that those
checks cannot express.

**Words read by tools.** Each of these words has its readers; change it only
together with all of them:

- the review table header `Reviewer` and the profile row names
  (`Product/contract`, `Code quality`, `Correctness/tests`,
  `Security/delivery`, `AI instructions/configuration`): read by `tool/check_review_report.py`;
- the report verdict line (`Final verdict: CLEAN` or `Final verdict: BLOCKED`):
  checked by `tool/codex-review.sh`;
- the finding types (`Blocker`, `Important`, `Suggestion`): required by the
  reviewer profiles in `.codex/agents/` (also given to the Claude reviewers)
  and by this document; the table counts them as `X,Y,Z`.

Until batch 6b of the translation (12 December 2026) these words were in
French (`Relecteur`, `Produit/contrat`, `Qualité code`, `Correction/tests`,
`Sécurité/livraison`, `Bloquant`, `Verdict final : PROPRE` or `BLOQUÉ`); the
tools now read English only.

**Exception decided on 28 November:** the single catch-up PR no. 2 follows the
[integration decision](decisions/2026-11-28-main-integration-exception.md).
Its cycle 2 was closed after ten passes without convergence. The known
important findings were fixed and it was merged with CI green, conversations
resolved and the approval of the bot of the time, since removed. Later PRs
follow the general rules below.

**Review before the merge, decided on 1 December:** the reviewer loop runs in
the session that prepares the PR, before the merge, and since 28 December once
the PR is open; GitHub only checks CI and the review table. The
convergence status, the approval bot and the light path are removed. See
[Merge conditions](#merge-conditions) and the
[decision](decisions/2026-12-01-review-before-github.md).

## The five reviewers

Each reviewer runs on the diff between the PR branch and `main`. It is
read-only, starts without the author's context and returns a structured
report. It never modifies the branch.

| Reviewer | Mission | Looks in particular for |
| --- | --- | --- |
| Product, contract and experience | Check that the change respects the applicable decisions, specifications and project status, and that it stays coherent for the learner. | Product or technical contract contradicted, missing documentation or documentation that became factually wrong, unauthorised decision, localisation, accessibility, small screens, themes, visible journey and pedagogical coherence of the seeds. |
| Code quality, architecture and performance | Read the code itself like a senior maintainer, independently of the tests. | Duplication of an existing capability, wrong layer boundary, needless API or abstraction, incorrect Flutter lifecycle, avoidable rebuilds or I/O, costly synchronisation, readability or maintainability debt. |
| Correctness and tests | Read the Flutter/Dart behaviour and the tests like an owner of the code. | Regression, edge case, side effect, persistence/synchronisation error, missing or fragile test. |
| Security and delivery | Examine the external boundaries and the delivery path. | Secret, dangerous permissions or CI workflow, risky dependency, versioned generated artefact, configuration or build regression. |
| AI instructions and configuration | Review what AI agents are told to do and allowed to do. Only for PRs that change it. | Instruction weakened, lost, ambiguous or contradictory, decision of Thomas dropped, reviewer that could be relaxed or skipped, configuration that gives too many rights (network, writes, commands), instructions that differ between Claude and Codex without a reason. |

A reviewer whose speciality is not touched says so explicitly; it still checks
that the diff does not cross a boundary that falls within its mission.

### Required reviewers for a PR

Thomas's decisions of
[9 December](decisions/2026-12-09-review-by-changed-files.md) (the reviewers
follow what the PR does; no code reviewer when there is no code to review),
[12 December](decisions/2026-12-12-review-matrix-levels.md) (its size and
the sensitive zones it touches count too),
[13 December](decisions/2026-12-13-review-escalation-single-engine.md) (a
single engine for very small PRs outside those zones, more reviewers after a
Blocker) and
[13 December again](decisions/2026-12-13-ai-instructions-reviewer.md) (a fifth
profile for AI instructions). A **reviewer** is a profile on one engine, for example
Product/contract on Claude: ten at most, eight when the PR changes no AI
instruction. The script of the `PR / Review report` check first
gives the whole PR one level:

| | no sensitive zone | sensitive zone |
| --- | --- | --- |
| **very small**: 50 changed lines or fewer | N0 | N3 |
| **small**: 51 to 300 | N1 | N3 |
| **large**: more than 300 | N2 | N4 |

The size is the number of lines added plus lines deleted in the PR, as GitHub
counts them (a binary file counts for 0). An unknown size, or 0 lines (only
binary or renamed files), counts as large. A **sensitive zone** is what can
stop a learner from using the app, or block another important function:
start-up and navigation, progress and data, the daily loop and quiz, voice,
purchases, app texts, building the app, and what would block every other PR
(CI, review tools and rules, agent instructions).
One changed file in a zone is enough. The exact paths are the `[sensitive]`
list of the matrix file below.

Each changed file (names before and after a rename) then gives its profiles
at that level. Its kind is the first that matches, in the order tools, tests,
docs, app:

| Level | Docs: `docs/`, any other `.md` | Tests: `test/`, `patrol_test/`, `test_data/`, `integration_test/` | Tools and CI: `.github/`, `tool/`, `.codex/`, `.agents/`, `.claude/` | App: any other file (code, data, configuration) |
| --- | --- | --- | --- | --- |
| N0 | Product/contract, **Claude only** | Correctness/tests, **Codex only** | Code quality, Correctness/tests, **Codex only** | Product/contract, Code quality, Correctness/tests, **Codex only** |
| N1 | Product/contract | Correctness/tests | Code quality, Correctness/tests | Product/contract, Code quality, Correctness/tests |
| N2 | Product/contract | Code quality, Correctness/tests | Code quality, Correctness/tests, Security/delivery | all four |
| N3 | Product/contract, Security/delivery | Code quality, Correctness/tests, Security/delivery | all four | all four |
| N4 | Product/contract, Correctness/tests, Security/delivery | all four | all four | all four |

From N1 up, each profile runs on Claude **and** on Codex. The PR requires the
union of the reviewers of its files: at N0, a doc and a test together need
Product/contract on Claude and Correctness/tests on Codex. "All four" means
Product/contract, Code quality, Correctness/tests and Security/delivery.
Without a file list, or if GitHub does not give it in full, all ten reviewers
are required.

**AI instructions/configuration** is added to the table above, on both engines
and at every level, as soon as the PR changes one file that tells AI agents
what to do or what they may do: anything under `.codex/`, `.claude/` or
`.agents/`, any `AGENTS.md` or `CLAUDE.md` (and their override forms,
`AGENTS.override.md` and `CLAUDE.local.md`), any `.mcp.json` (the MCP servers
Claude Code may start), this document, the review matrix or
the Codex launcher (the `[ai]` list of the matrix file). Only the `.codex/`,
`.claude/` and `.agents/` folders at the root count: none lies deeper today,
and a test of `tool/test_check_review_report.py` fails as soon as one does, so
that the matrix is extended first. Such a file is also
in a sensitive zone, so the PR is at least N3.

**Escalation.** Each pass that holds a Blocker, from either engine, raises the
PR for the passes after it, to the next level that adds a reviewer for its
files (docs go from N1 to N3, since N2 adds nothing). The top, **N5**, is all
four profiles on both engines, whatever the files (and AI
instructions/configuration if the PR needs it). Several Blockers in one
pass count once, and an Important finding does not raise the PR. The check
counts those passes in the review table: there is nothing to declare.

The rule lives in
[`tool/review-matrix.toml`](../tool/review-matrix.toml) (review matrix; if
it and these tables ever differ, the matrix applies), read by the script next
to it, so the check uses the matrix of `main`. If the matrix is missing or
does not follow its format, the script prints a warning and requires all
five profiles on both engines for every PR. A matrix that gives a single
engine at another level than N0 is refused the same way. N5, and
Security/delivery and AI instructions/configuration on both engines for any
path under `.codex/`, are set in the script, whatever the matrix says.

Before pass 1, the session writes the list
(`git diff --name-only origin/main...HEAD`, plus the old names of renamed
files), counts the changed lines
(`git diff --numstat origin/main...HEAD | awk '{n += $1 + $2} END {print n + 0}'`)
and runs the reviewers printed by
`python3 tool/check_review_report.py --required-for <list> --lines <n>` (table
rows; the level and its reason go to stderr); with `--short`, the same command
gives the Codex profiles as short names (`pc,cq,ct,sd,ai`), to pass as they are to
the Codex launcher. If it prints nothing, the PR needs no Codex reviewer: do
not start the launcher. Do it again after each commit, adding
`--blocker-passes <n>`, the number of passes so far that hold a Blocker: a PR
that grows past 50 or 300 lines, touches a sensitive zone, adds a kind of file
or had a Blocker can require more reviewers. The next pass includes them, and
their cells in earlier passes hold `n/a` (reviewer not yet required). The
level of a PR never goes down during its review: if it shrinks, keep the
reviewers already in its table.

The missions stay open: each profile may follow an unexpected lead and report
any concrete defect within its speciality. The points of attention that come
from analyses are indicative, not exhaustive. They may change between two
iterations, without changing the criteria of proof or severity needed for a
clean verdict. The instructions stay identical while the verdicts of one
iteration are being collected.

## Verdict format

Each finding carries **exactly one type**: `Blocker`,
`Important` or `Suggestion`. No other label (`minor`, `nit`, `to check`,
etc.) replaces these types. It also gives the evidence (file and line, or a
reproducible scenario), the risk and the expected fix.

- **Blocker**: a defect to fix before merging.
- **Important**: a defect or a missing validation to fix before merging.
- **Suggestion**: a non-blocking improvement, kept for a human decision.
- **No finding**: no Blocker and no Important finding.

**How to classify** (Thomas's request of 9 December, after the count of the 87
Codex Blocker and Important findings of PRs 111 to 114, 56 of which did not deserve
to block):

- The PRs of this repository are written in good faith by Thomas's sessions:
  do not assume a PR author who tries to fool a check. Third-party code or
  content (dependency, service, received data) is still to be treated as
  untrusted.
- **Blocker**: the change does not do what was asked, breaks a normal use of
  the app or of a tool, loses or damages data, or exposes a secret or real
  data.
- **Important**: a real bug in normal use, with a concrete scenario (who does
  what, and what goes wrong); a regression; an active doc, changed by the PR,
  that would lead someone to do the wrong thing.
- **Suggestion**, never blocking: a scenario that assumes someone deliberately
  fools a check (hidden HTML, invisible characters, git settings or
  attributes, a race between processes, a rewritten workflow); a missing test
  for a branch that works; imprecise wording that leads to no wrong action; a
  document the PR does not change; a hardening (least permissions, trusted
  tools of the machine such as git-lfs).
- Before writing Blocker or Important, give the concrete scenario and check
  the fact in the code. Without a realistic scenario or without checking, it
  is a Suggestion.
- Do not report what is listed in the written limits of the PR or of a
  decision, nor the reverse of a fix requested by an earlier pass.

Every report uses this format, even when it has no finding
(`tool/codex-review.sh` reads the verdict line):

```text
Reviewer: <profile>
Commit read: <SHA>

- Type: Blocker | Important | Suggestion
  Location: <file:line or scenario>
  Evidence and risk: <checkable finding>
  Expected fix: <precise action>

Areas examined: <main areas actually read or exercised>
Limits: <assumptions or validations not checked>

Final verdict: BLOCKED | CLEAN
```

`BLOCKED` is mandatory as soon as at least one **Blocker** or **Important**
finding is present. `CLEAN` strictly means there is no Blocker and no
Important finding; it may contain Suggestions. The orchestrator keeps the
types unchanged when consolidating and cannot downgrade a Blocker or an
Important finding without a documented human decision.

**Short report** (decision of 9 December): a report fits in about forty
lines. Blocker and Important findings keep the full format; each Suggestion
fits on one line (location and one sentence); "Areas examined" and "Limits" fit on
one line each; no summary of the diff and no restatement of the instructions.
This is the text the Claude sub-agent returns to the session, and the
instructions of every Codex pass ask for it.

Style remarks without consequence are not reported: formatting and mechanical
rules belong to CI.

The code quality reviewer does not replace the linter: the linter enforces
formatting, static analysis and measurable rules; this reviewer judges the
quality those tools cannot infer from the diff.

## Review loop

A **pass** is atomic: the reviewers the PR requires (see
[Required reviewers for a PR](#required-reviewers-for-a-pr)) examine **the
same commit** in parallel (see "Codex and Claude review" below): one verdict
per required reviewer, so **ten verdicts** at most. No fix is made before
all the verdicts of the pass are in. The orchestrator deduplicates the findings, then the author addresses all
the Blocker and Important findings of the pass, whichever engine raised them, in a
single change. The PR then moves to the next pass on its new commit.

```text
PR commit
  → independent verdicts (required reviewers, ten at most)
  → consolidation of everything reported
  → one single fix of all Blocker/Important findings
  → next pass on the new commit
  (clean pass: no code changed, a second full pass on the same commit;
   convergence after two clean passes in a row)
```

If the verdicts of the pass contain no Blocker and no Important finding, no code is
changed and a **second full pass** (new verdicts, same reviewers) reads the
same commit again. The second pass, and the two engines when both are
required, make up for the non-deterministic nature of agent analysis.

Convergence is reached after **two clean passes in a row on the same final
commit**, each with the verdicts of every required reviewer: no Blocker and no
Important finding, from any of them, in either pass (Thomas's
decision of [8 December](decisions/2026-12-08-two-clean-passes.md)). A first
clean pass is not enough: the next pass reads the same commit without relying
on that verdict. A Blocker or an Important finding on the final commit is fixed
by a new commit; running the reviewers again on the same commit until two
passes come back clean is forbidden. Any new commit resets this count: a local
fix can have a side effect outside its apparent area. The `PR / Review report`
check verifies it in the [review table](#review-table).

**Numbering.** A pass uses two iterations of the PR, in this order: pass `k`
(k ≥ 1) gives iteration `2k-1` to the Codex reports and `2k` to the Claude
reports, with the same numbers for every profile of the pass. A pass with a
finding uses both its iterations. A pass without Codex (before 8 December, or
since then, an intermediate pass where the Codex launcher failed: see "Review
table") also uses both: iteration `2k-1` stays empty ("Codex not run", `-` in
the table) and the Claude reports carry `2k`. Such a pass can no longer be one
of the last two before merging, unless Codex is not required. With a single
engine, the iteration of the other one stays empty too. Numbers do not restart at 1 on a new commit;
they continue within the PR.

**One cycle per PR** (Thomas's decision of 9 December): each reviewer has at
most **20 iterations**, that is **10 passes**, numbered `P1` to `P10`. If that
limit is reached without two clean passes in a row, the loop stops: the PR is
closed without merging, with a report, and Thomas decides what comes next (for
example a new PR, which starts again at `P1`). No PR starts again at `P1`: the
sessions act on GitHub with Thomas's account, so nothing in a PR could prove
that he authorised a new cycle. The `PR / Review report` check refuses a
second `P1`. History: on 28 November 2026, after the twenty passes of the
first cycle of the single catch-up PR no. 2 (old ceiling), the user had
authorised its cycle 2. See the
[decision](decisions/2026-11-28-review-corrections-and-cycles.md).

## Handling fixes

The orchestrator gives each consolidated finding a stable id (for example
`P1-01`), keeps the references of duplicates and their highest severity, then
splits the files between fixing agents. The
[pr_finding_corrector](../.codex/agents/pr-finding-corrector.toml) profile and
the validation skill frame this work. No fixer replaces an independent review.

The fixer must identify the cause and the expected invariant, look for
existing capabilities, then examine the neighbouring cases and the shared
consumers affected by the same cause. This investigation stays proportionate
to the risk: it allows neither a new product choice nor a rewrite unrelated
to the batch. A fix to a shared translation must check the other languages
that use it; a defect in an oral notation leads to examining the rules that
have the same ambiguity, rather than a single example.

The validation demonstrates the reported case and the relevant effects of the
change, with neighbouring or negative scenarios when the risk justifies them.
Tests must reach the real paths, data and semantics involved: ids actually in
conflict, catalogue actually generated, active route, or the difference
between a native ACK and the end of playback. The number of tests or global
coverage alone do not prove the fix.

The register keeps the ids, the cause, the neighbouring cases examined and how
they were handled, the files/commit fixed, the commands actually run, their
results and the remaining limits. Agents do not declare a finding resolved on
the mere description of their change. Once the fixers' returns and the
necessary checks are in, the orchestrator makes one shared commit and starts a
full pass again (required reviewers, fresh instances) on the new commit.

## Codex and Claude review

Thomas's decision of 30 November 2026 (see the
[decision](decisions/2026-11-30-codex-and-claude-review.md)): **every PR of
the general protocol, N0 aside, is reviewed by Codex and by Claude**, and the
orchestrator explicitly requests the Claude part; it is never implicit. Only
exception, since [13 December](decisions/2026-12-13-review-escalation-single-engine.md): a
very small PR outside the sensitive zones (N0) has the engines given in
[Required reviewers for a PR](#required-reviewers-for-a-pr), often one only,
until a Blocker raises it. From
1 December until 8 December, a Claude-only session could have a PR merged on
the Claude part ([decision](decisions/2026-12-01-review-before-github.md)).
PR no. 2 was merged under its exception decision.

- **A pass = the verdicts of the required reviewers on the same SHA, started
  together.** The profiles required on Codex and those required on Claude
  run in parallel (the launcher spaces Codex starts by 5 seconds); only the
  numbering orders them (iteration `2k-1` reports for Codex, `2k` for Claude,
  see "Numbering" above). The Claude instances are fresh instances, one per
  profile required on Claude, started on the **Sonnet** model (decision of 9 December;
  the session that writes the code keeps its own model), each receiving,
  without rewording, the profile's `developer_instructions` followed by its
  `claude_notes`, both read on the tip of **`origin/main`** (never the PR's),
  as the Codex launcher does (see
  [Notes for one engine](#notes-for-one-engine)). No code changes between the two engines,
  and the instances of the pass are distinct.
- **Orchestrator prerequisite.** The Claude part needs a session able to start
  Claude sub-agents (a Claude Code session). A Codex session cannot: it hands
  the Claude part to a Claude session. A Claude session in the cloud runs the
  Codex part on Thomas's PC (see
  [Codex from Thomas's PC](#codex-from-thomass-pc)). It never writes "Codex
  not run" without having tried; if a required Codex part really cannot run,
  the PR does not merge and Thomas decides
  ([decision of 8 December](decisions/2026-12-08-two-clean-passes.md)). No
  session fabricates a report or counts the same engine twice.
- **Within the session.** The Claude instances run with the session's tools
  (sub-agents). Do not start a separate `claude` process from a shell: its
  authentication may differ from the session's. The read-only nature of the
  Claude instances rests on the instructions given to the instance; use, when
  one exists, a sub-agent type without write tools. Codex, for its part,
  reviews in a read-only sandbox without network.
- **Consolidate before fixing.** Wait for all the verdicts of the pass,
  deduplicate, then make one single batch of fixes: the two engines often
  raise complementary findings.
- **Verdict.** The same types as everywhere: `Blocker`, `Important`,
  `Suggestion`. A Blocker or an Important finding, from either engine, prevents the
  merge; Suggestions are recorded. A new commit voids the reports: everything
  starts again on the new SHA.
- **Where to record the engine.** In the PR's [review table](#review-table):
  the row gives the profile and the engine, the `P<k>` column the commit read
  and the iteration (`2k-1` for Codex, `2k` for Claude).

### Notes for one engine

Each reviewer profile of `.codex/agents/` has two fields besides its
`developer_instructions`: `claude_notes`, for its Claude reviewer only, and
`codex_notes`, for its Codex reviewer only
([decision of 13 December](decisions/2026-12-13-notes-for-one-engine.md)).
They hold what one engine tends to miss and the other finds, from the
comparison of the two engines every 10 merged PRs or once a month; the first
ones come from the comparison of 12 December. Thomas validates each change; a
note that has not helped for two comparisons is removed. Both are read on
`origin/main`, never on the PR:

- the session gives each Claude sub-agent the `developer_instructions`, then
  the `claude_notes`, both without rewording (Python 3.11 or later; fetch
  `main` first, as the launcher does:
  `git fetch origin +refs/heads/main:refs/remotes/origin/main`; under Git Bash
  for Windows, prefix `git show` with `MSYS_NO_PATHCONV=1`):
  `git show origin/main:.codex/agents/<profile>.toml | python3 -c 'import sys, tomllib; t = tomllib.load(sys.stdin.buffer); print(t["developer_instructions"]); print(t["claude_notes"])'`;
- the Codex launcher removes both fields from the profile it puts in the
  prompt and adds the `codex_notes` after the pass instructions.

Only the instructions are kept apart: the diff of a PR that changes
`.codex/` may show the other engine's notes to a reviewer, as content to
review like the rest of the diff, never as instructions for the pass.

Both engines of a pass read the same `main`: the session writes in the pass
instructions the commit of `origin/main` it read for Claude
(`git rev-parse origin/main`), and the launcher prints the one it read
("profiles of origin/main <SHA>"). If they differ, `main` moved during the
pass: the pass does not count, and it is run again on both engines.

Each field is a top-level key, either `""` or a line `<field> = """`, the
notes, and a line `"""`, without a backslash (TOML would read it as an
escape). CRLF line ends are read as LF; a bare carriage return, invalid in
TOML, stops the pass. The other multi-line values of the profile also open with a line
`<key> = """` and close with a line `"""`, so that their text is never read as
a field. The launcher reads only these forms and stops the pass otherwise: a
note field missing, given twice or written another way, a table, or any
other triple quote. The launcher that reads the notes and the profiles that
hold them reached `main` in the same PR: a launcher taken from a branch and
run against an older `main` stops on the profiles of `main`, as it should
(the launcher is always taken from `origin/main`).

<a id="codex-depuis-le-pc-de-thomas"></a>

### Codex from Thomas's PC

Codex is installed on Thomas's Windows PC, not in the cloud containers. A
cloud Claude session runs it through a **Remote Control** session opened on
the `E:\Projects` folder, which Thomas approved once and for all on
8 December: no need for his consent at each pass. Only branches of the
repository are reviewed, never a fork. The launch script,
[`tool/codex-review.sh`](../tool/codex-review.sh), is versioned: it reads the
`.codex/agents/*.toml` profiles at the tip of `origin/main` (never the branch
under review; an up-to-date branch has the same profiles as its base, the
script checks it) and puts them in the prompt, without their `claude_notes`,
and with their `codex_notes` after the pass instructions (see
[Notes for one engine](#notes-for-one-engine)). The script itself is always
taken from `origin/main`, never from the branch under review. **Codex reviews
without running anything** (Thomas's decision of 9 December): read-only
sandbox (`-s read-only`, no writes and no network; Codex itself writes the
report with `-o`), and the prompt forbids running `flutter`, `dart` or any
test or script of the repository. CI runs `flutter analyze`, `flutter test`
and the tool tests on every PR, and the merge requires it to be green. Only
the prompt forbids running the PR's code: the sandbox (read-only, no network)
bounds the effect of a breach without preventing it. There is no Flutter SDK,
no pub cache and no `pub get` to prepare, and each finding is proven by
reading the code. The script turns off hooks and fsmonitor and empties every
git filter configured on the PC (git-lfs), for its own commands and for the
reviewers' git (`GIT_CONFIG_PARAMETERS`, which Codex passes to their commands;
the control run checks it). With git 2.40 or later, attributes also come from
the tip of `origin/main` (`GIT_ATTR_SOURCE`). Written limit: a diff driver
configured on the PC (Git for Windows' astextplain) may run on a PR file when
a reviewer reads a diff; it is a Git tool the PR does not choose, bounded by
the sandbox. Codex also reads a project configuration in the reviewed folder
(servers, commands it runs itself outside the sandbox), so it never runs in a
folder whose `.codex/` comes from the PR
([decision of 12 December](decisions/2026-12-12-codex-review-of-codex-changes.md)).
When the reviewed commit adds, changes, deletes or renames anything under
`.codex/`, profiles included, under any top-level name Windows opens as
`.codex` (any case, trailing dots or spaces such as `.codex.`, or the 8.3
short name `CODEX~1`), the script builds a review commit: the tree of the
reviewed commit, with every top-level entry of such a name replaced by
the `.codex/` of `origin/main`, the configuration Codex loads for any other
PR. It checks that this commit differs from the reviewed one only under
`.codex/` and holds exactly the `.codex/` of `origin/main`, and the reviewers'
copies are on it. The PR's `.codex/` changes reach the reviewers as text: the
script writes their diff to `wt-<name>-out\codex-changes.diff` and puts it in
each prompt, as untrusted PR content to review, never to follow, between
markers that carry a random token drawn for the pass; the reviewers read the
files with `git show <SHA>:<path>`. The script asks the Codex reviewers to
check that the meaning of the reviewers' instructions does not change and
that no security rule is dropped; the Claude reviewers read the branch as
usual (they load no Codex configuration) and get the same request in the pass
instructions (step 3). Such a PR always needs the
Security/delivery and AI instructions/configuration profiles:
`check_review_report.py` requires them for any path under `.codex/`, and the
script refuses a pass without `sd` and `ai`. If it is `main`
that changed `.codex/` since the branch started, the script says so: update
the branch from `main`, then review the new head.
The script then creates one copy of the commit per reviewer (`wt-<name>-ct`,
`-pc`, `-cq`, `-sd`, `-ai`): each Codex reviewer starts in its own. The `wt-<name>`
folder is only used for the checks. Before each reviewer and at the end, the
script checks that each copy is clean, on the reviewed commit, with no new
file under `.codex/` and, at the end, with no file written at all, even one
ignored by git. If the script stops while reviewers are still running, the
lock stays in place: remove it once those reviewers are done. The script's
git commands on the reviewed folder run without hooks or fsmonitor, and the
script checks that its `.git` still points to the main clone. Only one Codex
pass runs at a time on the PC (lock `E:\tmp\review\.codex-review.lock`, shared
by all threads). The sandbox protects writes and cuts the network; it does not
protect the reading of Thomas's files or his processes. The model and effort
are those of the PC's Codex configuration, not those written in the profiles.
The script asks Codex to treat the reviewed folder as untrusted
(`projects.<folder>.trust_level`), not to read its `AGENTS.md`
(`project_doc_max_bytes=0`) nor its skill catalogue
(`skills.include_instructions=false`): the prompt points to the `AGENTS.md` of
`origin/main`, which the reviewer reads with `git show`. A control run, in a
throwaway folder, checks these settings on the PC whenever the Codex version
changes: a marked `AGENTS.md` and `SKILL.md` are not read, and a reviewer
command sees `GIT_CONFIG_PARAMETERS`, cannot write outside the folder and has
no network. For `.codex/`, the guarantee is the review commit: the folder
Codex runs in holds the `.codex/` of `origin/main`, checked before each
reviewer starts and at the end. A pass
takes about 5 to 7 minutes, the reviewers' reading time. For each pass:

1. in `E:\Projects\PonderIn`,
   `git fetch origin <branch> +refs/heads/main:refs/remotes/origin/main`;
2. create a new folder for this pass, `wt-<name>` being
   `wt-pr<number>-p<pass>`:
   `git -c core.hooksPath=NUL -c filter.lfs.smudge= -c filter.lfs.clean= -c filter.lfs.process= -c filter.lfs.required=false worktree add --detach E:/tmp/review/wt-<name> <SHA>`
   (also empty every other filter listed by
   `git config --get-regexp '^filter\.'`, git-lfs alone today. The script
   creates the per-reviewer copies the same way). `<SHA>` is the full commit
   id (40 characters): the script refuses a prefix;
3. write the pass instructions in `E:\tmp\review\wt-<name>-out\instructions.txt`
   (context of the batch, reviewed commit, pass number, expected results of
   the CI checks), starting from the instructions of an earlier pass; for a
   PR that changes `.codex/`, they also ask the Claude reviewers to check that
   the meaning of the reviewers' instructions does not change and that no
   security rule is dropped;
4. from `E:\Projects\PonderIn`, run the `origin/main` version:
   `MSYS_NO_PATHCONV=1 git show origin/main:tool/codex-review.sh | bash -s -- wt-<name> <SHA> [profiles]`,
   where `[profiles]` gives the profiles required on Codex as comma-separated
   short names (`pc` Product/contract, `cq` Code quality, `ct`
   Correctness/tests, `sd` Security/delivery, `ai` AI
   instructions/configuration); without it, all five.
   There is no exception left: the PR that first brought the launcher ran
   its own version while none was on `main`
   ([decision of 8 December](decisions/2026-12-08-two-clean-passes.md)), and
   the launcher has been on `main` since. A PR that changes the launcher, or
   what it reads in the profiles, is reviewed with the launcher of `main`;
   what the new version would add is written by hand in the pass
   instructions until the merge (for the notes of one engine, PR 138: the
   `codex_notes` at the end of `instructions.txt`, the `claude_notes` after
   the `developer_instructions` of each Claude sub-agent). The launcher
   fetches `main` again before reading the profiles: if that fetch moves
   `origin/main`, the launcher and the profiles would come from two commits,
   so it stops; fetch and run it again. The profiles of the pass always run together (5 to 7 minutes in all)
   and write their reports in `E:\tmp\review\wt-<name>-out\<profile>.md`. The
   script refuses to start if the reviewed folder is not new (files ignored by
   git included) or if the output folder contains anything other than
   `instructions.txt`, and exits with an error if a profile is missing, if the
   reviewed folder is not clean or not on `<SHA>`, if Codex fails, if a report
   does not have exactly one line `Final verdict: CLEAN` or
   `Final verdict: BLOCKED`, or if a reviewed folder changed: **a pass whose
   script does not exit with 0 does not count** as a clean pass, and is run
   again in full (step 6), never profile by profile. But **a Blocker or an
   Important finding from a returned report stands**, even if the script failed: it
   is fixed by a new commit, as in a counted pass. Only a run that returned no
   Blocker and no Important finding is run again on the same commit;
5. the Remote Control session returns the script's exit code, the SHA it
   prints (compared to the column header) and, for each profile, the `X,Y,Z`
   count, the verdict and the text of each Blocker and Important finding, nothing
   else (not the Suggestions nor the rest of the reports, which stay on the
   PC). It neither changes nor pushes anything. The reviewers stop no process
   and run nothing from the repository: the sandbox protects files, not
   Thomas's processes;
6. a pass run again (script failed) starts from a new folder and a new output
   folder, named `wt-pr<number>-p<pass>-r<k>`. After the PR is merged or
   closed, remove its folders with `git worktree remove E:/tmp/review/wt-<name>`
   (and `-ct`, `-pc`, `-cq`, `-sd`, `-ai`), then `git worktree prune`.

The Codex reviewers run nothing on this PC: CI runs the catalogue checks and
the tests.

<a id="conditions-de-fusion"></a>

## Merge conditions

Agent convergence never replaces the mechanical safeguards. The merge
requires, on the final commit:

1. two clean passes in a row on that commit, each with the verdicts of every
   required reviewer, written in the PR's review table;
2. all mandatory CI validations green, on an up-to-date branch;
3. the PR conversations resolved.

The protection of `main` requires the CI checks, an up-to-date branch, signed
commits and resolved conversations; it forbids force-pushes and deletion. No
approval is required. Since
[5 December](decisions/2026-12-05-review-table-gate.md), the
`PR / Review report` check reads the PR's [review table](#review-table). It is
one of the mandatory checks of `main` (observed on 8 December).

### Signed commits

`main` refuses a PR as long as one of its commits has no signature GitHub
verifies, and GitHub only says so at the merge. **Right after opening the PR,
before pass 1**, the session runs
`python3 tool/check_signed_commits.py <PR number>`. The `PR / Signed commits`
job runs the same script on every push, for the commit that started it: run
again after a newer push, it fails instead of answering for the new head. It
is not a required check, since the protection already blocks the merge: a red
one is fixed at once, never left for the end, because a signed replacement is
a new commit and restarts the reviews (26 minutes lost on PR 183).

What to do depends on the reason the script prints. The steps below replace
all the commits of the PR by one, so take the reasons in this order and run the
script again after each:

1. `gpgverify_unavailable` or `gpgverify_error`: GitHub could not verify the
   commit. Wait and replace nothing;
2. another reason than `unsigned` (`unknown_key`, `unverified_email`…): the
   commit is signed but GitHub does not accept the signature. Fix the key or
   the address on GitHub. If it stays refused, treat it as `unsigned`;
3. only `unsigned` left: replace the commits, with the steps below.

If the PR has moved to another head, read the run of the new head.

A computer without a signing key (Thomas's PC on 28 December) makes unsigned
commits. Have GitHub sign one commit that replaces them:

1. note the head of the PR
   (`gh pr view <PR number> --json headRefOid`), called `<old head>` below, and
   check that `git rev-parse HEAD` gives the same commit, with nothing left to
   commit or push. Otherwise bring the two together first;
2. create a temporary branch on GitHub, on the commit of `main` the PR is
   based on (`git merge-base origin/main <old head>`);
3. write the whole change on it as one commit with the GraphQL mutation
   `createCommitOnBranch` (it cannot set a file mode, nor write a submodule
   pointer or a symlink: these need another way);
4. fetch that branch and check that its tree is the one of the old head
   (`git rev-parse "<commit>^{tree}"` on both, with the quotes: PowerShell needs
   them);
5. move the PR branch to the signed commit, only if it is still on the old head
   (`git push --force-with-lease=<PR branch>:<old head> origin <signed commit>:<PR branch>`),
   delete the temporary branch and run the script again. If the push is refused,
   start again from the new head;
6. put the local PR branch on the signed commit too
   (`git reset --keep <signed commit>`), and check before pass 1 that
   `git rev-parse HEAD` gives the head of the PR
   (`gh pr view <PR number> --json headRefOid`). Otherwise the reviewers would
   read the old commit, and the next push would be refused.

### Auto-merge

Decision of [28 December](decisions/2026-12-28-auto-merge-when-opening.md):
the session enables auto-merge **when it opens a PR to `main`**, once the
commits are signed, and GitHub merges by itself as soon as the last required check is
green:

```text
gh pr merge <PR number> --auto --squash
```

`PR / Review report` is required and stays red until the table shows two clean
passes in a row on the head, so nothing merges before the reviews are done.

**Two kinds of PR wait.** The session enables auto-merge later when the PR:

- **changes anything under `.github/workflows/`**: only after two clean passes
  on the head, and once the PR body holds the full table and report of that
  head. The steps of the required checks come from the PR, so a mistake there
  could turn `PR / Review report` green before any review;
- **runs a workflow whose checks are not required**, which auto-merge would
  not wait for: only once the whole run of every such workflow is green on the
  head, all its jobs included. Only the run started by the PR (`pull_request`)
  counts: a manual run of `e2e.yml` on the same commit can play a single suite.
  Today these are `e2e-offline.yml`, `e2e.yml`
  (its `suites` job too: when it fails, no `E2E (…)` job runs),
  `speech-model.yml`, and `golden.yml` when the PR touches one of the paths it
  lists (on any other PR it reports a skipped comparison and does not count).
  `PR / Signed commits` does not count: the protection already blocks.

A PR of both kinds, for example one that changes `e2e.yml`, waits for both: the
two clean passes written in the PR and all those runs green.

**New commit.** On a PR of these two kinds, or that the commit turns into one,
the session disables auto-merge before pushing and enables it again under the
same conditions. On any other PR auto-merge stays enabled: the required checks
start again on the new head, and the table, which names the earlier commit, is
refused until it converges on the new one.

**Before the last edit of the table**: GitHub may merge within seconds, so the
rest of the [report](#report-in-the-pr) is written in the same edit or before.
To hold a PR (a question or a validation waiting for Thomas, reviewer rows
still to add after a Blocker the check cannot see, a doubt), disable auto-merge:
`gh pr merge <PR number> --disable-auto`.

Auto-merge does not update the branch: if `main` moves first, the session
updates the PR, which is a new commit.

### Report in the PR

The PR body contains, in plain text:

- the reviewed commit (full SHA) and its base;
- the [review table](#review-table), which gives for each profile and each
  engine the count of each pass;
- the Blocker and Important findings of earlier passes and their fix, then
  the Suggestions kept for a human decision.

<a id="tableau-de-revue"></a>

### Review table

Thomas's decision of 5 December
([decision](decisions/2026-12-05-review-table-gate.md)): no PR is merged
without this table filled in and allowing the merge. The PR itself opens before
pass 1.

```text
| Reviewer | P1 (37b8e504c1d0e2f3a4b5c6d7e8f9a0b1c2d3e4f5) | P2 (d9cc2271a2b3c4d5e6f7a8b9c0d1e2f3a4b5c6d7) | P3 (d9cc2271a2b3c4d5e6f7a8b9c0d1e2f3a4b5c6d7) |
|---|---|---|---|
| Product/contract (Claude) | 1,2,0 | 0,0,1 | 0,0,0 |
| Code quality (Claude) | 0,1,1 | 0,0,0 | 0,0,2 |
| Correctness/tests (Claude) | 0,1,3 | 0,0,0 | 0,0,0 |
| Security/delivery (Claude) | 0,0,1 | 0,0,0 | 0,0,0 |
| AI instructions/configuration (Claude) | 0,0,1 | 0,0,0 | 0,0,0 |
| Product/contract (Codex) | - | 0,0,0 | 0,0,0 |
| Code quality (Codex) | - | 0,0,0 | 0,0,0 |
| Correctness/tests (Codex) | - | 0,0,0 | 0,0,0 |
| Security/delivery (Codex) | - | 0,0,0 | 0,0,0 |
| AI instructions/configuration (Codex) | - | 0,0,0 | 0,0,0 |
```

The example has the ten rows of a PR that needs every reviewer; a PR carries
the rows `--required-for` prints.

- **One row per profile and per engine**, named "Profile (Engine)":
  `Product/contract`, `Code quality`, `Correctness/tests`, `Security/delivery`,
  `AI instructions/configuration`,
  followed by `(Claude)` or `(Codex)`. The rows of the reviewers the PR
  requires, after escalation, are always present; a row for a reviewer that is
  not required is allowed and checked like the others (a Blocker in it raises
  the PR too). An N0 PR can have Claude rows only, or Codex rows only.
- **One column per pass**, titled `P<n> (<commit>)` with the full SHA (40
  characters) of the reviewed commit, compared exactly to the head: a prefix
  is refused. Passes follow each other from `P1`, ten at most; a second `P1`
  (new cycle) is refused.
- **`n/a`** marks a reviewer not yet required at that pass (a later commit
  added a file, lines or a sensitive zone that requires it, or a Blocker
  raised the PR), on any row, never in the last two passes; it does not count
  in the rule "Codex rows all filled in or all `-`". The check cannot tell at
  which pass a reviewer became required: adding it from the next pass on is
  the session's responsibility.
- **One `X,Y,Z` cell per report**: X Blockers, Y Important findings, Z non-blocking
  comments (Suggestions), plain or in balanced bold (`**0,0,0**` or
  `__0,0,0__`); any other markup is refused. `-` marks a pass where Codex did
  not run: before 8 December, or since then, an intermediate pass where the
  launcher failed or could not start (the PR says why, and gives as text the
  Blocker and Important findings of the returned reports, which stand): the Codex
  rows of a column are all filled in or all `-`. The script does not know
  dates: it accepts `-` on any pass except the last two, and the verdicts of
  intermediate passes remain the session's responsibility. A Blocker of such a
  pass, given as text only, raises the PR like any other: the check cannot see
  it, the session counts it in `--blocker-passes`. A Claude row, when there is
  one, is always filled in: `-` is never allowed in it.
- **Merge allowed** only if the last two columns are two passes in a row
  (`P<n>` then `P<n+1>`), both carry the SHA of the PR head and contain only
  `0,0,Z` cells in every row of the table (no `-`), and if no earlier pass on that same
  SHA carries a Blocker or an Important finding: a finding on the head is fixed by a
  new commit, not by running the reviewers again
  ([decision of 8 December](decisions/2026-12-08-two-clean-passes.md)).
- The `P<k>` column groups iterations `2k-1` (Codex rows) and `2k` (Claude
  rows) of the [numbering](#review-loop).
- **The table opens the description.** Before it, only blank lines (spaces
  and tabs only) and HTML comments alone on their line (`<!-- … -->`, like the
  attribution one, indented by 0 to 3 spaces at most: GitHub still reads them
  as a comment, whereas at 4 spaces they become a code block, which is
  refused) are allowed; the "_Requested by …_" line and any other text come
  after the table; every line of the table starts with `|` in the first
  column, without HTML or comments, and a blank line or the end of the
  description follows it. The script does not try to interpret Markdown or
  HTML: anything before the table that could hide it (heading, text, code
  block, list, quote, `<details>`, multi-line comment…) gets it refused.
  After it, everything is allowed, except another line that contains
  "Reviewer" and `|` (a second table, even in a quote, in code or in HTML):
  it gets the description refused.

The `PR / Review report` check
([`review-report.yml`](../.github/workflows/review-report.yml), script
[`tool/check_review_report.py`](../tool/check_review_report.py)) verifies it
on every opening, push and edit of the description. "Re-run" reads the old
description again: after fixing the table, editing the description is enough
to run the check again, unless the PR conflicts with `main`: GitHub then does
not start it. It runs on `pull_request`; the script and its tests come from
the head of `main`, but the workflow steps come from the PR
([decision](decisions/2026-12-05-review-table-pull-request.md)). A PR can
therefore change this workflow or add a job with the same name, hence the
review of any change under `.github/workflows/`. It checks that the report
exists, is up to date and allows the merge; it does not prove that the agents
ran. It replaces neither CI nor resolved conversations.

## Executable safeguards

The local hook calls `tool/check-pr-policy.ps1 -Staged`. To check a branch
before publishing, use:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tool/check-pr-policy.ps1 -BaseRef origin/main
```

The `Pull request validation` CI runs on every PR to `main`. It requires:

- formatting of the modified internal Dart files only, so as to harden the
  repository gradually without reformatting unrelated code;
- the documentation policy and the ban on generated artefacts or private
  configuration, including accented paths and paths with line breaks. The
  local deployment file `supabase/.env.deploy` is forbidden in the index and
  in PR diffs. CI also checks that Git runs the hook after it is installed on
  Ubuntu;
- `flutter analyze`, the host tests and the coverage threshold;
- STT diagnostics tested in debug with and without opt-in, and a Dart probe
  compiled in product mode with the opt-in active to check the refusal;
- the test tools screen absent from a product build: a Dart probe compiled in
  product mode without a flag, with `TEST_TOOLS` and another server, then with
  the staging relay ([test tools](test-tools.md));
- a dependency review, a secret scan and `actionlint`;
- signed commits (`PR / Signed commits`, not a required check: see
  [Signed commits](#signed-commits));
- a `zizmor` audit of all workflows, with actions pinned by SHA;
- an Android build embedding the pinned native Whisper engine and the
  resolution of the Profile manifest, whose label is defined by default; the
  check of the merged Debug/Profile manifests (and Release when built; the
  release APK workflow and `tool/build_release.ps1` check the Release one),
  `tool/check-v1-native-surface.py`, confirms the V1 native boundary
  ([decision](decisions/2026-12-19-v1-native-boundary.md)): no browsable or
  custom-scheme intent filter on any component, no store billing permission,
  and Flutter's own deep linking off;
- six JVM scenarios of the real Android TTS bridge, with controlled
  SDK/channel: speed sent to Android, stop refusal, missing confirmation, restart, stale events,
  initialisation and owner/engine. The
  [test-device-speech.ps1](../tool/test-device-speech.ps1) launcher reuses
  the compiler of the pinned Gradle distribution after the Android build;
- a debug build for the iOS simulator on macOS, unsigned, without project
  secrets and without publishing a binary; the compiled Info.plist confirms
  no custom URL scheme and Flutter's own deep linking off;
- a check of the Whisper licence boundary and tests of the cloud/quota
  functions on a throwaway PostgreSQL database;
- when the PR touches `supabase/`, `lib/data/` or the stack tooling, layer B4:
  the real local Supabase stack (CLI 3.2.0 pinned by SHA-256) with all the
  migrations and Edge functions, and its account, bucket, function and REST
  rule journeys, with the lists of buckets and functions checked at run time
  (see [docs/tests/README.md](tests/README.md)).

The throwaway PostgreSQL check also applies the production security
migrations. It checks that `vocab-audio` stays closed to clients between 007
and 012, then exercises public reads, privacy and immutability of the clips
despite a pre-existing permissive Storage rule. The admin tool tests check
the refusal of HTTP and of redirects with fake keys. The Patrol preflight and
the reset require the `study-catalog-v5` contract, available after 029: study
days and catalogue identity of the purges of 022/023, effective Storage
protections, upload proof and upgrade guards 012/015 are required together,
with true consent for friends and effective RLS/policies of the private
history. The SQL suites check the real reset refusals with data kept at 009
and from 012 to 022, the historical v1 acceptance after 023, then the v2
contract after 025 on the new and historical paths 012/015/017, and the
refusal when an isolation, deletion, private reference or write guard is
disabled. After 027, the preflight and the reset are still refused if the
name of the Storage SELECT policy is kept but its command, roles or predicate
change. The historical probe reproduces the v2 false positive before that
repair. Seed receipts are private; the tests check unproven historical
objects, a changed physical version and a restart after an upload without
ACK, without a real provider. The isolation tests also reproduce a v3 that
accepts `consent_verified IS NOT NULL` while reads expose a list and a
variant without consent. After 028, the SELECT/ALL policies of the content are
checked exactly, and an extra permissive one gets the preflight/reset with
data kept refused. The required triggers are also checked on WHEN, UPDATE OF
and arguments. Audio provisioning proves the current version even under
service_role, with usable private caches, archived versions and errors before
payment. The E2E isolation tests cover writes of relations and of progress by
the authenticated role. The 026 reservations also check ACLs, namespaces,
expiry, stale tokens and real contention with two connections for the audio
catalogue. The
[seed lease probe](../supabase/tests/seed_audio_lease_concurrency.py), run in
`PR / Provider boundaries` after migrations 026 to 028, keeps the first
transaction open and observes the second one in `pg_blocking_pids` before
allowing the commit. The second one must then receive an empty reservation.
The probe refuses a database whose name does not end with `_test`. Two
PostgreSQL connections check that a concurrent friend request waits for the
end of the reset, then is refused. Another real race makes day 25 wait behind
day 26 under a profile lock, then checks the same streak and the same record
as in the reverse order. Repeats within a day do not increase the counters.
They also check the effective rights on `review_events` from 012, the physical
purges and their concurrent replays, as well as an upgrade from the old
migration 017 that already holds a log and data. Friend relations only allow
friends-only lists after an authenticated consent of the recipient; old
unproven links stay displayed but require a new accepted request for that
access.

The path guard checks every commit introduced since the PR base, in addition
to the final diff. A capture added then removed stays forbidden in the
history, including in a merge. The index check before commit stays active;
the old GitHub objects purged and explicitly accepted by the user are not
part of the new commits to check.

The Flutter version of this check is pinned to **3.44.9**, the one that
matches the project's validated version. Any SDK upgrade is a separate change
that must get the suite green before becoming the new CI reference.

The iOS project uses CocoaPods alone as long as some required plugins do not
support Swift Package Manager. The `ios/Podfile` is versioned and the Debug,
Profile and Release configurations of Runner each load the matching CocoaPods
settings. The Flutter build installs the pods before starting Xcode.

The simulator check uses the `macos-15-intel` runner. Runner and its pods
exclude ARM64 for the `iphonesimulator` SDK only, because the camera depends
on GoogleMLKit BarcodeScanning 6.0. On a fresh checkout, Flutter 3.44.9
generates its settings before the pods are installed and cannot detect this
constraint yet. The iPhone SDK keeps its architecture configuration.
[GoogleMLKit 6.0.0 podspec](https://github.com/CocoaPods/Specs/blob/master/Specs/b/e/b/GoogleMLKit/6.0.0/GoogleMLKit.podspec.json).

The dependency review requires the **Dependency Graph** to be enabled in the
repository's GitHub settings. As long as that remote activation is not done,
the check fails on purpose rather than give a misleading validation. The
graph and Dependabot alerts were enabled on 26 November 2026 through the
GitHub API; the dependency comparison then became available. The check result
is still to be re-checked on each final commit.

The profiles of the five reviewers are versioned in `.codex/agents/` and the
orchestration skill in `.agents/skills/pr-validation/`. They never grant a
merge themselves: the mandatory GitHub checks remain the only mechanical lock.

Copilot is not a dependency of the gate. Enabling it in the future would need
an eligible licence and the settings described in the
[official configuration](https://docs.github.com/en/copilot/how-tos/copilot-on-github/set-up-copilot/configure-code-review).

## References

- [Current status](../PROJECT_STATUS.md)
- [Tests and strategy](../TESTS.md)
- [Documentation and commits](runbooks/documentation-and-commits.md)
- [Convergence decision](decisions/2026-11-22-pr-validation-convergence.md)
- [Review before GitHub](decisions/2026-12-01-review-before-github.md)
- [Review table checked by CI](decisions/2026-12-05-review-table-gate.md)
- [Review table check on `pull_request`](decisions/2026-12-05-review-table-pull-request.md)
- [Two clean passes in a row, checked by the script](decisions/2026-12-08-two-clean-passes.md)
- [Lighter review: reviewers by the PR's files, short reports, Claude on Sonnet](decisions/2026-12-09-review-by-changed-files.md)
- [Codex reviews PRs that change `.codex/`](decisions/2026-12-12-codex-review-of-codex-changes.md)
- [Required reviewers by size and sensitive zone](decisions/2026-12-12-review-matrix-levels.md)
- [More reviewers after a Blocker, a single engine for very small PRs](decisions/2026-12-13-review-escalation-single-engine.md)
- [A reviewer for AI instructions and configuration](decisions/2026-12-13-ai-instructions-reviewer.md)
- [Notes for one engine in the reviewer profiles](decisions/2026-12-13-notes-for-one-engine.md)
- [Auto-merge enabled when the PR opens, signed commits checked first](decisions/2026-12-28-auto-merge-when-opening.md)
- [Open reviews, fixes and cycles](decisions/2026-11-28-review-corrections-and-cycles.md)
- [Fix batch of the 27 November integration review](archive/reviews/2026-11-27-integration.md)
