# Plan — the test dashboard like Thomas's example

*Translated from French on 9 December 2026; the original is in the git
history of this file.*

**Lot 1 approved by Thomas on 5 December 2026** (choice "Lot 1 only
first"). Thomas provided an example dashboard ("Nightly QA
Health": HTML, `dashboard.css`, `themes.css`, `dashboard.js`, `board.js`,
`trend.js`, `seasons.js` and its acceptance checklist). The page of
[`tool/test_dashboard.py`](../../tool/test_dashboard.py) must get closer to
it. He judges the result of each lot before the next.

One PR at a time, reviewed as [`docs/pr-validation.md`](../pr-validation.md) requires. The page is in English ("English"
lot below), it stays readable without JavaScript, the E2E failure messages are never
published. The app code is not touched.

## Lots

1. **Visual base** — the example's stylesheets taken as they are
   (`tool/test_dashboard_example.css` = `dashboard.css`,
   `tool/test_dashboard_themes.css` = `themes.css` without the secret themes),
   the example's header (kicker, title, night, run, generation
   time, "Customise" and a "Display" menu with the themes in
   groups), the KPI tiles above the tabs (pass rate with its
   bar and its delta, passed, failed, skipped, chronic, behaviours
   verified, high risk without a test) and the pill tabs with the link
   to the CI run. As in the example, light and dark go through
   `data-theme`, a named theme through `data-palette` on its base. Our own
   variables (`OWN_VARS`) keep a 4.5:1 contrast for text. The
   tiles leave the default layout (`RETIRED`): a saved layout
   keeps its own, a "Number" block adds more. **Delivered.**
2. **Trend** — take over `trend.js` (hover, periods, free range,
   stacking).
3. **Block board** — take over `board.js` with the nights as JSON in the
   page; its blocks, plus ours (Pyramid, coverage). A saved
   layout is kept.
4. **Failures and not run** — pills, 7-night strip, rerun
   command, "Analyse with Claude" (without publishing the E2E messages), "Not run"
   section.
5. **Comfort** — secret themes and seasonal decorations (`seasons.js`).

**"English" lot**, between lots 1 and 2 — approved by Thomas on 5 December
2026 (choice "Separate lot, right after PR 95"): the page is used to apply for
international job offers, so all its text moves to English (header, tiles,
tabs, blocks, settings, notes, numbers and dates in the English style,
customisation script). The names of the features and behaviours come
from the catalogue `docs/tests/behaviours.md` and stayed in French, marked
`lang="fr"`, until the catalogue was translated into English on 9 December
2026; the `lang="fr"` marking was removed on 12 December 2026. A test checks
that no French word remains on the page, the catalogue's texts included. The following
lots write their text in English. **Delivered.**

**"Stacked bar" lot**, after the "English" lot — requested and approved by
Thomas on 6 December 2026 (choice "The lowest level of the pyramid"): the
"Coverage by feature and level" table shows a single bar per row, its
segments stacked in pyramid order (Unit in yellow, Integration in
green, etc., with a legend), then "n / N". A behaviour counts only
once, at the lowest level that tests it: a higher test only
revalidates what cannot be validated lower down, and a revalidation does not
count in the measures (Thomas's rule). Marking these revalidations
in the catalogue follows the [revalidations plan](2026-12-07-revalidations.md).
Clarified on 8 December: a higher test that proves another part counts. **Delivered.**
