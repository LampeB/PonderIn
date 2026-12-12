# Plan — modular test dashboard

*Translated from French on 9 December 2026; the original is in the git
history of this file.*

**Approved by Thomas on 5 December 2026** (choice "Widgets first"). Follows the
[dashboard plan](2026-12-04-test-dashboard.md), whose page is
published every night. Thomas wants a page of widgets, like a Confluence
dashboard, and a coverage table by feature and by level of the
pyramid. He provided the files of his own dashboard (`board.js`,
`themes.css`), attached to the project thread and not committed to the repository: lot A
takes from them what it keeps.

Three lots, one PR at a time; each lot starts only after the
previous one is merged. The session stops and warns Thomas if a lot fails or goes outside the
plan. The app code is not touched.

## Lots

A. **Widgets and themes** — the overview becomes a board of blocks. The
   "Customise" button lets the reader add and remove a block,
   move it (drag, row and column arrows), choose its width
   (⅓, ½, ⅔, full), rename it, add an empty space and go back to
   the default layout. The tiles become a block. A menu chooses the
   colour theme: system, light, dark, Solarized light and dark,
   GitHub light and dark, Monokai, Dracula, Nord, Gruvbox, One Dark and
   high contrast. Layout and theme are kept in the browser
   (`localStorage`). Without JavaScript, the page stays readable in the
   default layout and the system colours. Left aside: the
   secret themes and the decorations of the files provided. Delivered:
   `tool/test_dashboard_board.js` (included in the page by
   `tool/test_dashboard.py`), tested by `tool/test_test_dashboard_board.mjs`.
B. **Feature × level coverage** — a block: one row per
   feature of the [catalogue](../tests/behaviours.md), one column per
   level (Unit, Widget, Integration, Flow, E2E, Golden). Each cell
   gives "n / N" and the percentage, with the method in the header: "by
   behaviour" for now, "by line" on the day a files →
   feature table exists. E2E and Golden stay at 0 as long as the catalogue
   does not cite those tests. A layout already saved does not show
   a new block by itself: this lot decides how it appears there (for
   example added once at the end of the board). Delivered: the
   "Coverage by feature and level" block (block `matrix`, counted by
   `coverage` with `MATRIX_LEVELS` in `tool/test_dashboard.py`), with an "All levels" column; a
   behaviour counts in a level when a test of that level, cited by its
   proofs, ran that night (a skipped test does not count). Decision of the
   lot: a block that the reader has never been offered joins their
   saved layout once (except a board emptied on purpose), on a
   new row at the end of the board; a block removed after being seen stays
   removed (`arrive` in `tool/test_dashboard_board.js`).
C. **Configurable widgets** — each block that lends itself to it has its settings: period
   of the trend, number of errors shown, dimension of a matrix or of a
   breakdown, thresholds for flaky and chronic tests. Delivered: in
   "Customise" mode, each block that lends itself to it has its menus, kept with its
   place (`OPTIONS` in `tool/test_dashboard.py`). Tiles: threshold for
   flaky tests (≥ 2, 3 or 4 flips) and chronic ones (≥ 3, 5 or 7 nights).
   Pass rate and behaviours verified: period of 7, 14 or 30 nights.
   Feature × level coverage: rows by feature or by
   risk (the "dimension" of this table). Since the night before: number
   shown. Flaky tests: flip threshold and number shown. New
   block "Most frequent errors" (failure signatures, like the
   Failures tab) with the number of errors shown. The page carries all the
   variants and shows the default one, so it stays readable without
   JavaScript. The "Pyramid" block keeps its fixed breakdown (level and
   platform) and its 30 nights: it is the page's reference table.
