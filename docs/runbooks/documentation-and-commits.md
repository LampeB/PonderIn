# Documentation and commits

## First setup on a computer

On Windows, from the root of the repository.

```powershell
powershell -ExecutionPolicy Bypass -File tool/install-git-hooks.ps1
```

On Linux or macOS, use PowerShell 7.

```bash
pwsh -NoProfile -File tool/install-git-hooks.ps1
```

The script configures Git to use the versioned hooks in `.githooks/` and makes
the hook executable on Unix. Git keeps the hook's `100755` mode and its LF line
endings on every checkout. Run the setup again after a new clone or if
`git config --get core.hooksPath` returns another value.
The Ubuntu CI installs the hook in a throwaway repository and checks that a
real `git commit` containing a forbidden path is refused.

## Before a commit

1. Read [the project status](../../PROJECT_STATUS.md) and the linked
   specification.
2. Update the affected canonical document; update the project status when a
   feature, a limit or a priority really changes.
3. Stage the files, then commit. The hook checks the Markdown links and
   refuses application/configuration changes without a staged documentation
   file. It also refuses generated artifacts or private configuration and
   requires staged Dart files to be formatted.
   Git paths are read with their NUL separator. Accents and line breaks stay
   attached to their file name during the check.
   Deleting application, test or workflow files also requires a documentation
   update, in the index as in the PR diff. Deleted files are not subject to
   formatting; deleting old private data from the database is not a new
   introduction of that data.
   The same contract covers the `tool/` tools (deployment and validations), the
   app bridge `packages/ponderin_whisper/`, the versioned hooks, profiles and
   skills, all the GitHub configuration, and the root files for dependencies,
   build, Patrol and Git configuration.
   A change to these checks alone cannot avoid the documentation.
   The staged-link check reads the Markdown blobs and the targets in the
   index, with their Git case. A different working copy does not replace the
   content that will be committed; links inside a submodule are checked in the
   tree of the pinned commit.
   In a PR, the guard inspects the paths of every commit missing from the base
   branch. Deleting a forbidden file in a later commit still leaves the first
   commit refused.
   Keep the deployment token in `supabase/.env.deploy` on your own computer.
   The guard refuses this file in the index and in a PR. The template
   [`supabase/.env.deploy.example`](../../supabase/.env.deploy.example) can be
   versioned.

To check a whole branch before opening a PR:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tool/check-pr-policy.ps1 -BaseRef origin/main
```

The usual write access to the repository is reserved for LampeB. `main`
requires no approval. Since 5 December, the `PR / Review report` check reads
the review table with the script from `main` (see
[docs/pr-validation.md](../pr-validation.md#review-table)); it is one of
the required checks and, since 8 December, requires two clean passes in a row
on the head, with the verdicts of every reviewer the PR requires. Otherwise, CI is the only lock, and a PR can
change that CI, or add a job that imitates the name of a check. Before
extending write access or giving a token to another account, restore a
separation between author and reviewer (required approval or CODEOWNERS on
`.github/`, `tool/`, `.codex/` and `.agents/`). See the
[decision](../decisions/2026-12-01-review-before-github.md).

## Rare exemption

For a purely mechanical change that changes no contract, run:

```powershell
$env:DOCS_EXEMPT = '1'
git commit -m "chore: description" -m "Docs: exempt — precise mechanical reason"
Remove-Item Env:DOCS_EXEMPT
```

Never use this exemption to avoid settling a product or technical question.
The expected behaviour is to ask the question, then document the answer.
