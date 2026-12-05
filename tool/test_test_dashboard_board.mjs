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
  for (const saved of [null, "x", {}, [], [{ type: "gone" }], [null, 3, "a"]]) {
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
