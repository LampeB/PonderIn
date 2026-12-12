# Plan — generic widgets for the test dashboard

*Translated from French on 9 December 2026; the original is in the git
history of this file. Block, menu and option names quoted from the page
are given in English, as the page has shown them since the "English" lot of
the [example look plan](2026-12-05-dashboard-example-look.md).*

**Approved by Thomas on 5 December 2026** (choice "Approve the 3 PRs"). Follows
the [modular dashboard plan](2026-12-05-dashboard-widgets.md), whose
three lots are merged. Thomas wants generic widgets: what a widget shows is
chosen in the settings, instead of one block per content.

Three lots, one PR at a time; each lot starts only after the
previous one is merged. The session stops and warns Thomas if a lot fails or goes outside the
plan. The app code is not touched.

Common rules:

- a generic widget can be added several times, each with its own
  settings;
- today's blocks become presets of these widgets: the
  default layout and the page read without JavaScript do not change;
- a layout already saved moves to the new widgets without losing anything
  (place, width, title, settings), and a block already seen does not come back
  by itself.

## Lots

1. **Number and Chart** — a "Number" widget: the indicator is chosen
   (all the figures of the night, pass rate, passed, failed, skipped,
   flaky, chronic, behaviours verified, high risk without a test),
   with the thresholds for flaky and chronic. A "Chart" widget:
   the indicator is chosen (pass rate, behaviours verified), the
   period (7, 14 or 30 nights) and, for the rate, a filter by level or by
   platform. The tiles and the two curves become presets.
   Delivered: blocks `number` and `chart` (`MULTI`, `BLOCK_TITLES` in
   `tool/test_dashboard.py`); the `tiles`, `rate` and `verified` blocks of a
   saved layout become these blocks (`RENAMED`). Each
   generic block has a template (`<template>`) that carries all its variants; the
   cards of the default layout carry only their own.
2. **Table** — the rows are chosen (feature, risk, level,
   platform), the columns (levels, platforms) and the measure
   (behaviours tested, tests, rate, duration). The Pyramid and the
   feature × level table become presets: the Pyramid therefore becomes
   configurable. Delivered: block `table` (in `MULTI`); the `pyramid`
   and `matrix` blocks of a saved layout become this block (`RENAMED`).
   Tests that prove no behaviour have their own row. The list of
   blocks seen keeps the preset of a generic block (`preset` in
   `DEFAULT_LAYOUT`), so that a new preset arrives once with its
   settings. Approved by Thomas on 2026-12-05: a menu is
   shown only if it changes the block (`when`, "Rate filter" becomes
   "Filter"); additions so that the Pyramid stays an identical preset: the
   "Level and platform" rows and the "Measures" columns (tests, failed,
   rate, total and average time); the "Failures" measure takes over the
   Pyramid's "Failed" column. Cost, also approved: the template carries the 55 variants of the Table, the
   demo page grows from about 266 to 491 KB (about 44 KB compressed). Lot
   3 must not make it grow as much; otherwise, build the
   variants in the script from the aggregates.
3. **List** — the source is chosen (new failures, recovered, flaky,
   chronic, frequent errors), the count and the threshold. Today's three
   lists become presets. Delivered: block `list` (in
   `MULTI`); the `changes`, `errors` and `flaky` blocks of a saved
   layout become this block (`RENAMED`), with their old count shown
   by default when the reader had not chosen one (`defaults`). The threshold
   is that of the source: flips for flaky tests, red nights for
   chronic ones (`when`). Approved by Thomas on 2026-12-05: so that
   "Since the night before" stays an identical preset, one source
   gathers the new failures and the recovered ones; it is the source of a List
   that is added. The demo page gains about 8 KB.
