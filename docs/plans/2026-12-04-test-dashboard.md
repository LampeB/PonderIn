# Plan — test dashboard

*Translated from French on 9 December 2026; the original is in the git
history of this file.*

**Approved by Thomas on 4 December 2026**, based on the files of a nightly
test dashboard that he provided (acceptance checklist, team page, trend),
attached to the project thread and not committed to the repository: lot 2 takes into its PR
what it keeps of them.
Three lots, one PR at a time; each lot starts only after the
previous one is merged. The session stops and warns Thomas if a lot fails or goes outside the
plan. The app code is not touched.

## Lots

1. **Measure** — each test level writes a JSON report in CI:
   number of tests, result and time. Format and sources:
   [docs/tests/README.md, "Test report"](../tests/README.md#test-report).
   Delivered for the app on the host (unit, widget, data, flow; golden as soon as
   the level has tests), the Deno server (B1, B2) and the Android E2E.
   The database (B3) and local Supabase (B4) run in CI without output
   per test; measuring them means touching their scripts (one entry per
   SQL script, one case per check of `local_stack.py`). Thomas's decision
   of 5 December: this work is given to a separate thread, outside this
   plan. The iOS E2E has no CI run, so there is nothing to measure while it
   does not exist. Thomas's decision of 5 December: the Android Patrol suites
   (with Supabase accounts, run only on `main` with
   `PATROL_E2E_ACTIVATION`, set since 5 December) count as the app's E2E (level `e2e`).
   Since V1-18 (24 December), these suites use no account, no secret and
   no activation variable: see [nightly E2E](../nightly-e2e.md).
2. **Page** — a single static page, adapted from the files provided, for the
   PonderIn team only. Dimensions: platform, test level and
   behaviour of the [catalogue](../tests/behaviours.md) (ids such as `DATA-01`).
   "Pyramid" blocks (tests, pass rate, total and average time per
   level, trend) and "Coverage" (behaviours per feature
   from the catalogue and `tool/check-behaviours.ps1`, linked tests, rate,
   high-risk behaviours without a test in red, night-by-night curve).
   Kept: tiles, grouped failures, flaky tests, archive. Left aside:
   secret themes and decorations. Delivered: `tool/test_dashboard.py`, a page readable
   without JavaScript, detailed in [docs/tests/README.md, "Test dashboard page"](../tests/README.md#test-dashboard-page).
   Also left aside to keep it simple: the AI help button. The
   customisable block layout and the theme choice, left aside
   here, are taken up by the [plan of 5 December](2026-12-05-dashboard-widgets.md).
3. **Publication** — a nightly run on `main` gathers the reports
   (`tool/test_report.py merge`), keeps the compact history and publishes the page
   on GitHub Pages, in a sub-folder of the existing `gh-pages` branch.
   It only gathers the nightly reports (E2E run with the `all` target) and
   does not touch the other pages of `gh-pages`. Lot 1 only produces the
   Flutter reports on push (`test.yml`) and the server ones only on PRs
   (`pr-validation.yml`): this nightly run must therefore also run
   those tests on `main`. Before publishing, this lot decides what
   comes out of the E2E failure messages: a Pages page is more durable and more
   visible than the 7-day artifacts they come from. Delivered:
   `.github/workflows/test-dashboard-nightly.yml` and
   `tool/test_dashboard_reports.sh`, detailed in
   [docs/tests/README.md, "Nightly publication"](../tests/README.md#nightly-publication).
   Decision: the E2E failure messages are never published (only their
   signature, without e-mail, URL or token); the other messages lose their
   e-mails, URLs and tokens.
