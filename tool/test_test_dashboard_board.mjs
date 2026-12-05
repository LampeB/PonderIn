// The layout rules of the dashboard's board (tool/test_dashboard_board.js), without a browser.
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import test from "node:test";

const board = createRequire(import.meta.url)("./test_dashboard_board.js");
const KNOWN = { tiles: 1, pyramid: 1, rate: 1, verified: 1 };
const DEFAULTS = [
  { id: "btiles", type: "tiles", width: "full", row: 0 },
  { id: "brate", type: "rate", width: "half", row: 1 },
  { id: "bverified", type: "verified", width: "half", row: 1 },
];

test("no saved layout, or nothing usable in it, gives the default layout", () => {
  for (const saved of [null, "x", {}, [{ type: "gone" }], [null, 3, "a"]]) {
    const layout = board.load(saved, DEFAULTS, KNOWN);
    assert.deepEqual(layout.map((b) => [b.id, b.type, b.width, b.row]),
      [["btiles", "tiles", "full", 0], ["brate", "rate", "half", 1], ["bverified", "verified", "half", 1]]);
  }
});

test("a saved layout keeps known blocks and spaces, with sane values", () => {
  const layout = board.load([
    { id: "bok", type: "pyramid", width: "two", row: 7, col: 9, title: "x".repeat(200) },
    { id: "<img>", type: "spacer", width: "huge", row: "1" },
    { id: "bgone", type: "removed-block", width: "half", row: 0 },
    { id: "brate", type: "rate", width: "third", row: 7, col: -3, title: 5 },
  ], DEFAULTS, KNOWN);
  assert.deepEqual(layout.map((b) => b.type), ["spacer", "pyramid", "rate"]);
  const [space, pyramid, rate] = layout;
  assert.match(space.id, /^b[a-z0-9]{1,12}$/);
  assert.equal(space.width, "full");
  assert.deepEqual([space.row, pyramid.row, rate.row], [0, 1, 1]);
  assert.equal(pyramid.col, 5);
  assert.equal(pyramid.title.length, 80);
  assert.equal(rate.col, 0);
  assert.equal(rate.title, "");
});

test("rows are renumbered without holes, in a stable order", () => {
  const layout = board.normalize([
    { id: "ba", row: 5 }, { id: "bb", row: 2 }, { id: "bc", row: 5 }, { id: "bd", row: 2 },
  ]);
  assert.deepEqual(layout.map((b) => [b.id, b.row]), [["bb", 0], ["bd", 0], ["ba", 1], ["bc", 1]]);
  assert.deepEqual(board.rows(layout).map((r) => r.map((b) => b.id)), [["bb", "bd"], ["ba", "bc"]]);
});

test("start columns follow each other, keep a chosen column, and wrap when full", () => {
  assert.deepEqual(board.starts([{ id: "a", width: "third" }, { id: "b", width: "half" }]), { a: 0, b: 2 });
  assert.deepEqual(board.starts([{ id: "a", width: "third", col: 1 }, { id: "b", width: "third", col: 4 }]),
    { a: 1, b: 4 });
  // pushed past the block before it
  assert.deepEqual(board.starts([{ id: "a", width: "half", col: 0 }, { id: "b", width: "third", col: 1 }]),
    { a: 0, b: 3 });
  // a chosen column past the edge is pulled back so the block fits
  assert.deepEqual(board.starts([{ id: "a", width: "two", col: 5 }]), { a: 2 });
  // no room left: back to its own column, under the others
  assert.deepEqual(board.starts([{ id: "a", width: "two" }, { id: "b", width: "half" }]), { a: 0, b: 0 });
});

test("a block moves to the row above or below, or to a new row past the edges", () => {
  const fresh = () => board.load(null, DEFAULTS, KNOWN);
  let layout = board.moveRow(fresh(), "brate", -1);
  assert.deepEqual(layout.map((b) => [b.id, b.row]), [["btiles", 0], ["brate", 0], ["bverified", 1]]);
  layout = board.moveRow(fresh(), "btiles", -1);
  assert.deepEqual(layout.map((b) => [b.id, b.row]), [["btiles", 0], ["brate", 1], ["bverified", 1]]);
  layout = board.moveRow(fresh(), "bverified", 1);
  assert.deepEqual(layout.map((b) => [b.id, b.row]), [["btiles", 0], ["brate", 1], ["bverified", 2]]);
  assert.equal(layout.find((b) => b.id === "bverified").col, undefined);
  assert.deepEqual(board.moveRow(fresh(), "nope", 1).map((b) => b.id), ["btiles", "brate", "bverified"]);
});

test("inherited names, repeated blocks and repeated ids are not kept", () => {
  const layout = board.load([
    { id: "bx", type: "constructor", width: "half", row: 0 },
    { id: "by", type: "__proto__", width: "half", row: 0 },
    { id: "bz", type: "rate", width: "toString", row: 0 },
    { id: "bz", type: "spacer", width: "third", row: 1 },
    { id: "bw", type: "rate", width: "half", row: 1 },
    { id: "bz", type: "spacer", width: "third", row: 1 },
  ], DEFAULTS, KNOWN);
  assert.deepEqual(layout.map((b) => [b.type, b.width]), [["rate", "full"], ["spacer", "third"], ["spacer", "third"]]);
  assert.equal(new Set(layout.map((b) => b.id)).size, 3);
  assert.equal(layout[0].id, "bz");
  // nothing usable: the default layout
  assert.deepEqual(board.load([{ type: "hasOwnProperty" }, { type: "toString" }], DEFAULTS, KNOWN).map((b) => b.id),
    ["btiles", "brate", "bverified"]);
});

test("a nudge moves one column, stays in the grid, and pins the others of the row", () => {
  const fresh = () => board.load([
    { id: "ba", type: "tiles", width: "third", row: 0 },
    { id: "bb", type: "rate", width: "third", row: 0 },
  ], DEFAULTS, KNOWN);
  let layout = board.nudge(fresh(), "bb", 1);
  assert.deepEqual(layout.map((b) => [b.id, b.col]), [["ba", 0], ["bb", 3]]);
  layout = board.nudge(fresh(), "ba", -1);
  assert.equal(layout[0].col, 0);
  layout = board.nudge(board.nudge(board.nudge(board.nudge(fresh(), "bb", 1), "bb", 1), "bb", 1), "bb", 1);
  assert.equal(layout[1].col, 4);
});

test("a drop on a strip, in a row's free space, or beside a block", () => {
  const fresh = () => board.load(null, DEFAULTS, KNOWN);
  const shape = (layout) => layout.map((b) => [b.id, b.row]);
  assert.deepEqual(shape(board.drop(fresh(), "bverified", { gap: 0 })),
    [["bverified", 0], ["btiles", 1], ["brate", 2]]);
  assert.deepEqual(shape(board.drop(fresh(), "btiles", { gap: 2 })), [["brate", 0], ["bverified", 0], ["btiles", 1]]);
  let layout = board.drop(fresh(), "brate", { row: 0, col: 3 });
  assert.deepEqual(shape(layout), [["btiles", 0], ["brate", 0], ["bverified", 1]]);
  assert.equal(layout[1].col, 3);
  layout = board.drop(fresh(), "bverified", { beside: "brate", after: false });
  assert.deepEqual(layout.map((b) => b.id), ["btiles", "bverified", "brate"]);
  assert.equal(layout[1].col, undefined);
  layout = board.drop(fresh(), "btiles", { beside: "bverified", after: true });
  assert.deepEqual(shape(layout), [["brate", 0], ["bverified", 0], ["btiles", 0]]);
  // onto itself or an unknown block: unchanged
  assert.deepEqual(shape(board.drop(fresh(), "brate", { beside: "brate" })), shape(fresh()));
  assert.deepEqual(shape(board.drop(fresh(), "brate", { beside: "nope" })), shape(fresh()));
});

test("an empty board stays empty", () => {
  assert.deepEqual(board.load([], DEFAULTS, KNOWN), []);
});

test("the column arrows see the free room of the block's own line", () => {
  // two 2/3 blocks: the second wraps under the first
  const blocks = [{ id: "ba", width: "two", row: 0 }, { id: "bb", width: "two", row: 0 }];
  assert.deepEqual(board.room(blocks), { ba: [false, true], bb: [false, true] });
  blocks[1].col = 1;
  assert.deepEqual(board.room(blocks), { ba: [false, true], bb: [true, true] });
  blocks[1].col = 2;
  assert.deepEqual(board.room(blocks), { ba: [false, true], bb: [true, false] });
  // on one line: a third next to a half leaves room on the right of the half only
  assert.deepEqual(board.room([{ id: "ba", width: "third" }, { id: "bb", width: "half" }]),
    { ba: [false, false], bb: [false, true] });
  assert.deepEqual(board.room([{ id: "ba", width: "third", col: 1 }, { id: "bb", width: "third", col: 4 }]),
    { ba: [true, true], bb: [true, false] });
});

test("a block alone in the first or last row cannot go further", () => {
  const layout = board.load(null, DEFAULTS, KNOWN);
  assert.deepEqual(board.canMove(layout, "btiles"), [false, true]);
  assert.deepEqual(board.canMove(layout, "brate"), [true, true]);
  const single = board.load([{ id: "ba", type: "tiles", width: "full", row: 0 }], DEFAULTS, KNOWN);
  assert.deepEqual(board.canMove(single, "ba"), [false, false]);
  assert.deepEqual(board.canMove(layout, "nope"), [false, false]);
});

test("a block the reader was never offered joins a saved board once, at the end", () => {
  const saved = board.load([{ id: "brate", type: "rate", width: "half", row: 0 }], DEFAULTS, KNOWN);
  // tiles and verified were seen, then removed: they stay out; pyramid is new
  const defaults = DEFAULTS.concat([{ id: "bpyramid", type: "pyramid", width: "full", row: 2 }]);
  let layout = board.arrive(saved, defaults, ["tiles", "rate", "verified"]);
  assert.equal(saved.length, 1);  // the input is left as it was
  assert.deepEqual(layout.map((b) => [b.id, b.type, b.width, b.row]),
    [["brate", "rate", "half", 0], ["bpyramid", "pyramid", "full", 1]]);
  // seen now: nothing more joins, and a block already there is not added twice
  layout = board.arrive(layout, defaults, ["tiles", "rate", "verified"]);
  assert.equal(layout.length, 2);
  // a taken id gets a fresh one
  const taken = board.arrive([{ id: "bpyramid", type: "rate", width: "half", row: 0 }], defaults, ["tiles", "rate", "verified"]);
  assert.notEqual(taken[1].id, "bpyramid");
});

test("a visit: new blocks join a saved board, an empty board stays empty, seen only grows", () => {
  const known = { tiles: 1, rate: 1, verified: 1, pyramid: 1 };
  const defaults = DEFAULTS.concat([{ id: "bpyramid", type: "pyramid", width: "full", row: 2 }]);
  const first = ["tiles", "rate", "verified"];
  const saved = [{ id: "brate", type: "rate", width: "half", row: 0 }];
  // first visit since the new block, no seen list yet: the first blocks stand for it
  let visit = board.upgrade(saved, board.load(saved, DEFAULTS, known), null, first, defaults, known);
  assert.deepEqual(visit.layout.map((b) => b.type), ["rate", "pyramid"]);
  assert.equal(visit.changed, true);
  assert.deepEqual(visit.seen, ["tiles", "rate", "verified", "pyramid"]);
  // next visit: nothing joins, nothing to save
  visit = board.upgrade(visit.layout, visit.layout, visit.seen, first, defaults, known);
  assert.equal(visit.changed, false);
  // an emptied board stays empty
  visit = board.upgrade([], [], null, first, defaults, known);
  assert.deepEqual([visit.layout, visit.changed], [[], false]);
  // no saved board: the default layout, untouched
  visit = board.upgrade(null, board.load(null, defaults, known), "junk", first, defaults, known);
  assert.equal(visit.changed, false);
  // a page with fewer blocks keeps the blocks seen on a newer one
  visit = board.upgrade(saved, saved, ["tiles", "rate", "verified", "pyramid", "matrix"], first, DEFAULTS,
    { tiles: 1, rate: 1, verified: 1 });
  assert.ok(visit.seen.includes("matrix"));
});

const SPEC = {
  period: { kind: "show", default: "30", values: [["7", "7"], ["30", "30"]] },
  flips: { kind: "atleast", default: "2", values: [["2", "2"], ["3", "3"]] },
  count: { kind: "limit", default: "2", values: [["1", "1"], ["2", "2"], ["all", "all"]] },
};

test("settings keep only known names and values", () => {
  const options = { rate: SPEC };
  assert.deepEqual(board.cleanOpts("rate", { period: "7", flips: "9", count: 2, other: "x" }, options), { period: "7" });
  assert.deepEqual(board.cleanOpts("rate", "junk", options), {});
  assert.deepEqual(board.cleanOpts("tiles", { period: "7" }, options), {});
  assert.deepEqual(board.cleanOpts("rate", { __proto__: { period: "7" } }, options), {});
  const layout = board.load([{ id: "brate", type: "rate", width: "half", row: 0, opts: { period: "7", x: 1 } }],
    DEFAULTS, KNOWN, options);
  assert.deepEqual(layout[0].opts, { period: "7" });
});

test("settings decide which variants and items show", () => {
  const entries = [
    { show: { period: "7" } }, { show: { period: "30" } },
    { atleast: { flips: 3 }, items: ["count"] }, { atleast: { flips: 2 }, items: ["count"] },
    { atleast: { flips: 4 }, items: ["count"] }, { atleast: { flips: 5 }, items: ["count"] },
  ];
  // defaults: 30 nights, at least 2 flips, the first 2 items
  assert.deepEqual(board.decide(entries, SPEC, {}).hidden, [true, false, false, false, true, true]);
  // at least 3 flips, every item: the 2-flip item goes, the others stay
  const r = board.decide(entries, SPEC, { period: "7", flips: "3", count: "all" });
  assert.deepEqual(r.hidden, [false, true, false, true, false, false]);
  assert.equal(r.empty.count, false);
  // nothing left: the note shows
  assert.equal(board.decide([{ atleast: { flips: 2 }, items: ["count"] }], SPEC, { flips: "3" }).empty.count, true);
  assert.equal(board.decide([], SPEC, {}).empty.count, true);
});

test("a variant may list several values of a setting", () => {
  const spec = { metric: { kind: "show", default: "all", values: [["all", ""], ["rate", ""], ["failed", ""]] } };
  const entries = [{ show: { metric: "all rate" } }, { show: { metric: "all failed" } }];
  assert.deepEqual(board.decide(entries, spec, {}).hidden, [false, false]);
  assert.deepEqual(board.decide(entries, spec, { metric: "rate" }).hidden, [false, true]);
  assert.deepEqual(board.decide(entries, spec, { metric: "failed" }).hidden, [true, false]);
});

const RENAMED = {
  tiles: { type: "number", opts: { metric: "all" } },
  rate: { type: "chart", opts: { metric: "rate" } },
  verified: { type: "chart", opts: { metric: "verified" } },
};
const GENERIC = { number: 1, chart: 1, pyramid: 1 };
const GENERIC_OPTIONS = {
  number: { metric: { kind: "show", default: "all", values: [["all", ""], ["rate", ""]] },
    flips: { kind: "show", default: "3", values: [["2", ""], ["3", ""]] } },
  chart: { metric: { kind: "show", default: "rate", values: [["rate", ""], ["verified", ""]] },
    period: { kind: "show", default: "30", values: [["7", ""], ["30", ""]] } },
};

test("blocks that became generic keep their place, title and settings, and may repeat", () => {
  const saved = [
    { id: "bt", type: "tiles", width: "full", row: 0, title: "Mes chiffres", opts: { flips: "2" } },
    { id: "bv", type: "verified", width: "third", row: 1, col: 4, opts: { period: "7", metric: "rate" } },
    { id: "br", type: "rate", width: "half", row: 1 },
    { id: "bc", type: "chart", width: "half", row: 2, opts: { metric: "verified" } },
    { id: "bp", type: "pyramid", width: "full", row: 3 },
    { id: "bq", type: "pyramid", width: "full", row: 4 },
  ];
  const layout = board.load(saved, DEFAULTS, GENERIC, GENERIC_OPTIONS, RENAMED, ["number", "chart"]);
  assert.deepEqual(layout.map((b) => [b.id, b.type, b.width, b.row, b.title, b.opts]), [
    ["bt", "number", "full", 0, "Mes chiffres", { metric: "all", flips: "2" }],
    ["bv", "chart", "third", 1, "", { metric: "verified", period: "7" }],   // the preset wins over a stray value
    ["br", "chart", "half", 1, "", { metric: "rate" }],
    ["bc", "chart", "half", 2, "", { metric: "verified" }],
    ["bp", "pyramid", "full", 3, "", {}],                                     // a block that is not generic: once
  ]);
  assert.equal(layout[1].col, 4);
  // the saved entries are left as they were
  assert.equal(saved[0].type, "tiles");
});

test("blocks are seen by their preset: a new preset of a generic block arrives with its settings", () => {
  const defaults = [
    { id: "btiles", type: "number", preset: "tiles", width: "full", row: 0, opts: { metric: "all" } },
    { id: "brate", type: "chart", preset: "rate", width: "half", row: 1, opts: { metric: "rate" } },
    { id: "bverified", type: "chart", preset: "verified", width: "half", row: 1, opts: { metric: "verified" } },
    { id: "bpyramid", type: "pyramid", width: "full", row: 2 },
  ];
  // the reader removed both charts before they became generic: they do not come back
  const saved = [{ id: "bt", type: "tiles", width: "full", row: 0 }];
  const layout = board.load(saved, defaults, GENERIC, GENERIC_OPTIONS, RENAMED, ["number", "chart"]);
  let visit = board.upgrade(saved, layout, ["tiles", "rate", "verified"], [], defaults, GENERIC, ["number", "chart"]);
  assert.deepEqual(visit.layout.map((b) => b.type), ["number", "pyramid"]);
  // seen by preset, never by the type of a generic block
  assert.deepEqual(visit.seen, ["tiles", "rate", "verified", "pyramid"]);
  // with no seen list, the first blocks are read the same way
  visit = board.upgrade(saved, layout, null, ["tiles", "rate", "verified", "pyramid"], defaults, GENERIC, ["number", "chart"]);
  assert.deepEqual(visit.layout.map((b) => b.type), ["number"]);
  assert.equal(visit.changed, false);
  // a new preset of a generic block arrives, with its settings, even next to another block of its type
  const more = defaults.concat([{ id: "bnew", type: "chart", preset: "trend", width: "half", row: 3,
    opts: { metric: "verified", period: "7" } }]);
  visit = board.upgrade(saved, layout, ["tiles", "rate", "verified", "pyramid"], [], more, GENERIC, ["number", "chart"]);
  assert.deepEqual(visit.layout.map((b) => [b.id, b.type, b.opts]),
    [["bt", "number", { metric: "all" }], ["bnew", "chart", { metric: "verified", period: "7" }]]);
  assert.equal(visit.seen.indexOf("trend") >= 0, true);
  // a list kept when generic blocks were seen by type (lot 1) gets the presets this page has of that type,
  // and keeps no type: a preset added later still arrives
  visit = board.upgrade(saved, layout, ["number", "chart", "pyramid"], [], more, GENERIC, ["number", "chart"]);
  assert.deepEqual(visit.layout.map((b) => b.id), ["bt"]);
  assert.deepEqual(visit.seen, ["tiles", "rate", "verified", "trend", "pyramid"]);
  // with no seen list, a block of the saved board counts as seen under the name it was saved with
  const table = [{ id: "bmatrix", type: "table", preset: "matrix", width: "full", row: 0, opts: { cols: "level" } }];
  const known = { table: 1 }, renamed = { matrix: { type: "table", opts: { cols: "level" } } };
  const savedMatrix = [{ id: "bm", type: "matrix", width: "full", row: 0 }];
  const loaded = board.load(savedMatrix, table, known, {}, renamed, ["table"]);
  visit = board.upgrade(savedMatrix, loaded, null, ["tiles"], table, known, ["table"]);
  assert.deepEqual(visit.layout.map((b) => b.id), ["bm"]);
  // a board that already holds a block of a generic type still gets that type's new preset, once
  const savedChart = [{ id: "bt", type: "number", width: "full", row: 0, opts: { metric: "all" } },
    { id: "br", type: "chart", width: "half", row: 1, opts: { metric: "rate" } }];
  const loadedChart = board.load(savedChart, more, GENERIC, GENERIC_OPTIONS, RENAMED, ["number", "chart"]);
  visit = board.upgrade(savedChart, loadedChart, ["tiles", "rate", "verified", "pyramid"], [], more, GENERIC,
    ["number", "chart"]);
  assert.deepEqual(visit.layout.map((b) => [b.id, b.opts]),
    [["bt", { metric: "all" }], ["br", { metric: "rate" }], ["bnew", { metric: "verified", period: "7" }]]);
  visit = board.upgrade(visit.layout, visit.layout, visit.seen, [], more, GENERIC, ["number", "chart"]);
  assert.equal(visit.changed, false);
});

// the presets of the table, as in RENAMED and DEFAULT_LAYOUT (tool/test_dashboard.py, checked by its tests)
const TABLE_RENAMED = {
  pyramid: { type: "table", opts: { rows: "pair", cols: "measures" } },
  matrix: { type: "table", opts: { cols: "level", measure: "behaviours" } },
};
const TABLE_DEFAULTS = [
  { id: "bpyramid", type: "table", preset: "pyramid", width: "full", row: 0, opts: { rows: "pair", cols: "measures" } },
  { id: "bmatrix", type: "table", preset: "matrix", width: "full", row: 1,
    opts: { rows: "feature", cols: "level", measure: "behaviours" } },
];
const TABLE_OPTIONS = { table: {
  rows: { kind: "show", default: "feature", values: [["feature", ""], ["risk", ""], ["pair", ""]] },
  cols: { kind: "show", default: "level", values: [["measures", ""], ["level", ""]] },
  measure: { kind: "show", default: "behaviours", values: [["behaviours", ""], ["tests", ""]], when: { cols: ["level", "platform"] } } } };

test("the pyramid and the matrix become tables, keep their settings and do not come back once removed", () => {
  // a board of lot 1: the reader's matrix by risk keeps its rows
  const saved = [{ id: "bp", type: "pyramid", width: "full", row: 0, title: "Ma pyramide" },
    { id: "bm", type: "matrix", width: "full", row: 1, opts: { rows: "risk" } }];
  const layout = board.load(saved, TABLE_DEFAULTS, { table: 1 }, TABLE_OPTIONS, TABLE_RENAMED, ["table"]);
  assert.deepEqual(layout.map((b) => [b.id, b.type, b.title, b.opts]), [
    ["bp", "table", "Ma pyramide", { rows: "pair", cols: "measures" }],
    ["bm", "table", "", { rows: "risk", cols: "level", measure: "behaviours" }]]);
  // the seen list of lot 1 holds the old names: nothing joins, and the presets stay seen by name
  let visit = board.upgrade(saved, layout, ["number", "pyramid", "chart", "features", "matrix"], [], TABLE_DEFAULTS,
    { table: 1 }, ["table"]);
  assert.deepEqual(visit.layout.map((b) => b.id), ["bp", "bm"]);
  assert.equal(visit.changed, false);
  assert.deepEqual(visit.seen.filter((t) => ["pyramid", "matrix", "table"].includes(t)), ["pyramid", "matrix"]);
  // a reader who removed the matrix does not get it back
  const noMatrix = [saved[0]];
  const loaded = board.load(noMatrix, TABLE_DEFAULTS, { table: 1 }, TABLE_OPTIONS, TABLE_RENAMED, ["table"]);
  visit = board.upgrade(noMatrix, loaded, ["pyramid", "matrix"], [], TABLE_DEFAULTS, { table: 1 }, ["table"]);
  assert.deepEqual(visit.layout.map((b) => b.id), ["bp"]);
  // a lost seen list does not bring a preset back next to its own block
  const current = [{ id: "bp", type: "table", width: "full", row: 0, opts: { rows: "pair", cols: "measures" } },
    { id: "bm", type: "table", width: "full", row: 1, opts: { rows: "feature", cols: "level", measure: "behaviours" } }];
  visit = board.upgrade(current, current, null, ["pyramid"], TABLE_DEFAULTS, { table: 1 }, ["table"], TABLE_OPTIONS);
  assert.deepEqual(visit.layout.map((b) => b.id), ["bp", "bm"]);
  // nor next to a block that shows the same by its defaults: the migrated matrix has no rows, a new table no setting
  for (const opts of [{ cols: "level", measure: "behaviours" }, {}]) {
    const migrated = [current[0], { id: "bm", type: "table", width: "full", row: 1, opts }];
    visit = board.upgrade(migrated, migrated, null, ["pyramid"], TABLE_DEFAULTS, { table: 1 }, ["table"], TABLE_OPTIONS);
    assert.deepEqual(visit.layout.map((b) => b.id), ["bp", "bm"]);
  }
  // a setting without effect is not compared: by measures, the measure does not matter
  const byMeasures = [{ id: "bt", type: "table", width: "full", row: 0, opts: { rows: "pair", cols: "measures", measure: "tests" } },
    current[1]];
  visit = board.upgrade(byMeasures, byMeasures, null, [], TABLE_DEFAULTS, { table: 1 }, ["table"], TABLE_OPTIONS);
  assert.deepEqual(visit.layout.map((b) => b.id), ["bt", "bm"]);
  // a table that shows something else does not hold the preset
  const other = [current[0], { id: "bx", type: "table", width: "full", row: 1, opts: { rows: "risk" } }];
  visit = board.upgrade(other, other, null, ["pyramid"], TABLE_DEFAULTS, { table: 1 }, ["table"], TABLE_OPTIONS);
  assert.deepEqual(visit.layout.map((b) => b.id), ["bp", "bx", "bmatrix"]);
});

// the presets of the list, as in RENAMED and DEFAULT_LAYOUT (tool/test_dashboard.py, checked by its tests)
const LIST_RENAMED = {
  changes: { type: "list", opts: { source: "changes" }, defaults: { count: "all" } },
  errors: { type: "list", opts: { source: "errors" }, defaults: { count: "5" } },
  flaky: { type: "list", opts: { source: "flaky" }, defaults: { count: "20" } },
};
const LIST_DEFAULTS = [
  { id: "bchanges", type: "list", preset: "changes", width: "half", row: 0, opts: { source: "changes", count: "all" } },
  { id: "berrors", type: "list", preset: "errors", width: "half", row: 0, opts: { source: "errors", count: "5" } },
  { id: "bflaky", type: "list", preset: "flaky", width: "full", row: 1, opts: { source: "flaky", count: "20" } },
];
const LIST_OPTIONS = { list: {
  source: { kind: "show", default: "changes", values: [["changes", ""], ["new", ""], ["flaky", ""], ["errors", ""]] },
  flips: { kind: "atleast", default: "2", values: [["2", ""], ["3", ""]], when: { source: ["flaky"] } },
  count: { kind: "limit", default: "10", values: [["5", ""], ["10", ""], ["20", ""], ["all", ""]] } } };

test("the three lists become lists that keep the old defaults and the reader's settings", () => {
  const saved = [{ id: "bc", type: "changes", width: "half", row: 0 },
    { id: "be", type: "errors", width: "half", row: 0, opts: { count: "10" } },
    { id: "bf", type: "flaky", width: "full", row: 1, title: "Mes instables", opts: { flips: "3" } }];
  const layout = board.load(saved, LIST_DEFAULTS, { list: 1 }, LIST_OPTIONS, LIST_RENAMED, ["list"]);
  assert.deepEqual(layout.map((b) => [b.id, b.type, b.title, b.opts]), [
    ["bc", "list", "", { source: "changes", count: "all" }],    // the old default count, not the list's
    ["be", "list", "", { count: "10", source: "errors" }],      // the reader's count wins over the old default
    ["bf", "list", "Mes instables", { flips: "3", source: "flaky", count: "20" }]]);
  // a count the list does not have gives the old default too
  const odd = board.load([{ id: "be", type: "errors", width: "half", row: 0, opts: { count: "7" } }], LIST_DEFAULTS,
    { list: 1 }, LIST_OPTIONS, LIST_RENAMED, ["list"]);
  assert.deepEqual(odd[0].opts, { count: "5", source: "errors" });
  // the seen list of lot 1 holds the old names, which are the presets: nothing joins
  const visit = board.upgrade(saved, layout, ["changes", "errors", "flaky"], [], LIST_DEFAULTS, { list: 1 }, ["list"],
    LIST_OPTIONS);
  assert.deepEqual(visit.layout.map((b) => b.id), ["bc", "be", "bf"]);
  assert.equal(visit.changed, false);
  // a reader who removed the errors list does not get it back: the old name counts as seen
  const noErrors = [saved[0], saved[2]];
  const loaded = board.load(noErrors, LIST_DEFAULTS, { list: 1 }, LIST_OPTIONS, LIST_RENAMED, ["list"]);
  assert.deepEqual(board.upgrade(noErrors, loaded, ["changes", "errors", "flaky"], [], LIST_DEFAULTS, { list: 1 },
    ["list"], LIST_OPTIONS).layout.map((b) => b.id), ["bc", "bf"]);
});

test("a menu shows only where its block's other settings give it an effect", () => {
  const spec = { metric: { default: "rate" }, filter: { default: "all", when: { metric: ["rate"] } } };
  assert.equal(board.relevant(spec, "filter", {}), true);
  assert.equal(board.relevant(spec, "filter", { metric: "verified" }), false);
  assert.equal(board.relevant(spec, "metric", { metric: "verified" }), true);
});
