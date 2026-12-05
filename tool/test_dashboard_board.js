// The overview of the test dashboard as a board of blocks the reader moves, sizes, renames, adds and
// removes ("Personnaliser"), and the colour theme of the page. Both are kept in this browser only.
// Adapted from the dashboard files Thomas provided (board.js, themes.css). Plan:
// docs/plans/2026-12-05-dashboard-widgets.md. Inlined in the page by tool/test_dashboard.py; the pure
// layout functions are tested by tool/test_test_dashboard_board.mjs (node --test).
(function () {
  "use strict";

  var WIDTHS = { third: "⅓", half: "½", two: "⅔", full: "Pleine" };
  var SPAN = { third: 2, half: 3, two: 4, full: 6 };
  var ID = /^b[a-z0-9]{1,12}$/;

  function uid() { return "b" + Math.random().toString(36).slice(2, 9); }

  // A saved layout, kept only where it still makes sense: known block types (or empty spaces), a known
  // width, a number for the row. Anything else falls back to the default layout.
  function load(saved, defaults, known) {
    var list = Array.isArray(saved) ? saved : defaults;
    list = list.filter(function (b) { return b && typeof b === "object" && (known[b.type] || b.type === "spacer"); });
    if (!list.length) list = defaults;
    return normalize(list.map(function (b, i) {
      return {
        id: ID.test(b.id) ? b.id : uid(), type: b.type, width: SPAN[b.width] ? b.width : "full",
        row: typeof b.row === "number" && isFinite(b.row) ? b.row : i,
        col: typeof b.col === "number" && isFinite(b.col) ? Math.max(0, Math.min(5, Math.floor(b.col))) : undefined,
        title: typeof b.title === "string" ? b.title.slice(0, 80) : ""
      };
    }));
  }
  // rows numbered 0..n-1 with no hole, blocks in row order (a stable sort keeps their order in a row)
  function normalize(list) {
    var sorted = list.map(function (b, i) { return [b, i]; })
      .sort(function (a, b) { return a[0].row - b[0].row || a[1] - b[1]; }).map(function (p) { return p[0]; });
    var seen = {}, next = 0;
    sorted.forEach(function (b) { if (!(b.row in seen)) seen[b.row] = next++; b.row = seen[b.row]; });
    return sorted;
  }
  function rows(layout) {
    var out = [];
    layout.forEach(function (b) { (out[b.row] = out[b.row] || []).push(b); });
    return out.filter(Boolean);
  }
  // start column (0-5) per block: its own, pushed past the one before; with no room left it wraps under
  function starts(blocks) {
    var cursor = 0, out = {};
    blocks.forEach(function (b) {
      var span = SPAN[b.width], want = typeof b.col === "number" ? Math.min(b.col, 6 - span) : 0;
      var s = Math.max(want, cursor);
      if (s + span > 6) s = want;
      out[b.id] = s;
      cursor = s + span;
    });
    return out;
  }
  // a block moved to the row above or below: onto the end of that row, a new first or last row past the edges
  function moveRow(layout, id, step) {
    var i = layout.findIndex(function (b) { return b.id === id; });
    if (i < 0) return layout;
    var moved = layout.splice(i, 1)[0];
    delete moved.col;
    moved.row += step < 0 ? -1 : 1;
    if (moved.row < 0) { layout.forEach(function (b) { b.row++; }); moved.row = 0; }
    layout.push(moved);
    return normalize(layout);
  }

  var api = { load: load, normalize: normalize, rows: rows, starts: starts, moveRow: moveRow, SPAN: SPAN };
  if (typeof module !== "undefined" && module.exports) module.exports = api;
  if (typeof document === "undefined") return;

  // ---------- colour theme ----------
  var THEME_KEY = "ponderin-tests:theme";
  var picker = document.getElementById("theme-pick");
  function store(key, value) { try { localStorage.setItem(key, JSON.stringify(value)); } catch (e) { /* private mode */ } }
  function read(key) { try { return JSON.parse(localStorage.getItem(key)); } catch (e) { return null; } }
  if (picker) {
    var themes = Array.prototype.map.call(picker.options, function (o) { return o.value; });
    var current = read(THEME_KEY);
    picker.value = themes.indexOf(current) >= 0 ? current : "";
    picker.addEventListener("change", function () {
      var value = themes.indexOf(picker.value) >= 0 ? picker.value : "";
      if (value) document.documentElement.dataset.palette = value;
      else delete document.documentElement.dataset.palette;
      store(THEME_KEY, value);
    });
  }

  // ---------- board ----------
  var board = document.getElementById("board");
  var source = document.getElementById("board-default");
  if (!board || !source) return;
  var LAYOUT_KEY = "ponderin-tests:layout";
  var DEFAULT = JSON.parse(source.textContent);
  var statics = {}, names = {};
  board.querySelectorAll("[data-block]").forEach(function (el) {
    statics[el.dataset.block] = el;
    var h = el.querySelector("h2");
    names[el.dataset.block] = h ? h.textContent : el.dataset.block;
    el.remove();
  });
  var editing = false;
  var layout = load(read(LAYOUT_KEY), DEFAULT, statics);

  function save() { store(LAYOUT_KEY, layout); }
  function find(id) { return layout.findIndex(function (b) { return b.id === id; }); }
  function nameOf(b) { return b.title || (b.type === "spacer" ? "Espace vide" : names[b.type]); }
  function button(attrs, label, text) {
    var el = document.createElement("button");
    el.type = "button";
    Object.keys(attrs).forEach(function (k) { el.setAttribute(k, attrs[k]); });
    el.setAttribute("aria-label", label);
    el.title = label;
    el.textContent = text;
    return el;
  }
  function editBar(b, room) {
    var bar = document.createElement("div");
    bar.className = "bbar";
    bar.draggable = true;
    var grip = document.createElement("span");
    grip.className = "grip";
    grip.title = "Glisser pour déplacer";
    grip.textContent = "⠿";
    bar.appendChild(grip);
    var input = document.createElement("input");
    input.type = "text";
    input.maxLength = 80;
    input.value = b.title;
    input.placeholder = b.type === "spacer" ? "Espace vide" : names[b.type];
    input.setAttribute("data-title", "");
    input.setAttribute("aria-label", "Titre du bloc");
    bar.appendChild(input);
    var widths = document.createElement("span");
    widths.className = "bwidths";
    Object.keys(WIDTHS).forEach(function (w) {
      var el = button({ "data-width": w, "aria-pressed": String(w === b.width) }, "Largeur " + WIDTHS[w], WIDTHS[w]);
      if (w === b.width) el.className = "on";
      widths.appendChild(el);
    });
    bar.appendChild(widths);
    if (b.width !== "full") {
      var left = button({ "data-nudge": "-1" }, "Une colonne à gauche", "←");
      var right = button({ "data-nudge": "1" }, "Une colonne à droite", "→");
      left.disabled = !room[0];
      right.disabled = !room[1];
      bar.appendChild(left);
      bar.appendChild(right);
    }
    bar.appendChild(button({ "data-row-move": "-1" }, nameOf(b) + " : rangée au-dessus", "↑"));
    bar.appendChild(button({ "data-row-move": "1" }, nameOf(b) + " : rangée en dessous", "↓"));
    bar.appendChild(button({ "data-remove": "" }, "Retirer " + nameOf(b), "✕"));
    return bar;
  }
  function blockEl(b, start, room) {
    var wrap = document.createElement("div");
    wrap.className = "slot w-" + b.width + (b.type === "spacer" ? " spacer" : "");
    wrap.dataset.id = b.id;
    if (b.width !== "full") wrap.style.setProperty("--c", start + 1);
    if (editing) wrap.appendChild(editBar(b, room));
    if (b.type === "spacer") {
      var hole = document.createElement("div");
      hole.className = editing ? "spacer-edit" : "spacer-gap";
      if (editing) hole.textContent = "Espace vide";
      wrap.appendChild(hole);
    } else {
      var card = statics[b.type].cloneNode(true);
      var h = card.querySelector("h2");
      if (h && b.title) h.textContent = b.title;
      wrap.appendChild(card);
    }
    return wrap;
  }
  function gap(r) {
    var el = document.createElement("div");
    el.className = "row-gap";
    el.dataset.gap = r;
    el.textContent = "Nouvelle rangée";
    return el;
  }
  function render() {
    board.classList.toggle("editing", editing);
    board.textContent = "";
    var all = rows(layout);
    all.forEach(function (blocks, r) {
      if (editing) board.appendChild(gap(r));
      var line = document.createElement("div");
      line.className = "board-row";
      line.dataset.row = r;
      var st = starts(blocks);
      blocks.forEach(function (b, k) {
        var end = st[b.id] + SPAN[b.width], prev = blocks[k - 1], next = blocks[k + 1];
        var left = st[b.id] > (prev && st[prev.id] < st[b.id] ? st[prev.id] + SPAN[prev.width] : 0);
        var right = end < (next && st[next.id] > st[b.id] ? st[next.id] : 6);
        line.appendChild(blockEl(b, st[b.id], [left, right]));
      });
      board.appendChild(line);
    });
    if (!editing) return;
    board.appendChild(gap(all.length));
    var add = document.createElement("div");
    add.className = "addbar";
    var label = document.createElement("span");
    label.className = "muted small";
    label.textContent = "Ajouter un bloc";
    add.appendChild(label);
    var present = layout.map(function (b) { return b.type; });
    Object.keys(statics).filter(function (t) { return present.indexOf(t) < 0; }).forEach(function (t) {
      add.appendChild(button({ "data-add": t }, "Ajouter " + names[t], "+ " + names[t]));
    });
    add.appendChild(button({ "data-add": "spacer" }, "Ajouter un espace vide", "+ Espace vide"));
    var reset = button({ "data-reset": "" }, "Revenir à la disposition de départ", "Disposition de départ");
    reset.className = "reset";
    add.appendChild(reset);
    board.appendChild(add);
  }

  board.addEventListener("click", function (e) {
    var t = e.target.closest("button");
    if (!t || !editing) return;
    var slot = t.closest(".slot"), i = slot ? find(slot.dataset.id) : -1;
    if (t.dataset.width && i >= 0) layout[i].width = t.dataset.width;
    else if (t.dataset.nudge && i >= 0) {
      var line = layout.filter(function (b) { return b.row === layout[i].row; }), st = starts(line);
      line.forEach(function (b) { b.col = st[b.id]; });  // the others stay where they stand
      layout[i].col = st[layout[i].id] + Number(t.dataset.nudge);
    } else if (t.dataset.rowMove && i >= 0) layout = moveRow(layout, layout[i].id, Number(t.dataset.rowMove));
    else if (t.hasAttribute("data-remove") && i >= 0) { layout.splice(i, 1); layout = normalize(layout); }
    else if (t.dataset.add) {
      var kind = t.dataset.add;
      if (kind !== "spacer" && !statics[kind]) return;
      layout.push({ id: uid(), type: kind, width: kind === "spacer" ? "third" : "full", title: "", row: rows(layout).length });
    } else if (t.hasAttribute("data-reset")) layout = load(null, DEFAULT, statics);
    else return;
    save();
    render();
  });
  board.addEventListener("change", function (e) {
    var t = e.target, slot = t.closest(".slot"), i = slot ? find(slot.dataset.id) : -1;
    if (i < 0 || !t.hasAttribute("data-title")) return;
    layout[i].title = t.value.trim().slice(0, 80);
    save();
    render();
  });

  // ---------- drag and drop: beside a block, in a row's free space, or on a strip between rows ----------
  var dragged = null, dropCol = 0;
  function clearMarks() {
    board.querySelectorAll(".drop-before,.drop-after,.drop-into,.drop-gap").forEach(function (el) {
      el.classList.remove("drop-before", "drop-after", "drop-into", "drop-gap");
    });
    board.querySelectorAll(".drop-ghost").forEach(function (el) { el.remove(); });
  }
  function aim(line, x) {
    var b = layout[find(dragged)], span = SPAN[b.width];
    var r = line.getBoundingClientRect(), gapPx = parseFloat(getComputedStyle(line).columnGap) || 0;
    var colW = (r.width - 5 * gapPx) / 6;
    dropCol = Math.max(0, Math.min(6 - span, Math.floor((x - r.left) / (colW + gapPx))));
    var ghost = document.createElement("div");
    ghost.className = "drop-ghost";
    ghost.style.left = dropCol * (colW + gapPx) + "px";
    ghost.style.width = span * colW + (span - 1) * gapPx + "px";
    line.appendChild(ghost);
  }
  board.addEventListener("dragstart", function (e) {
    var w = e.target.closest(".slot");
    if (!editing || !w || e.target.closest("input,button")) return;
    dragged = w.dataset.id;
    w.classList.add("dragging");
    e.dataTransfer.effectAllowed = "move";
    try { e.dataTransfer.setData("text/plain", dragged); } catch (err) { /* some browsers need it, none read it */ }
  });
  board.addEventListener("dragover", function (e) {
    if (!dragged) return;
    e.preventDefault();
    clearMarks();
    var strip = e.target.closest(".row-gap");
    if (strip) { strip.classList.add("drop-gap"); return; }
    var w = e.target.closest(".slot");
    if (w && w.dataset.id !== dragged) {
      var r = w.getBoundingClientRect();
      w.classList.add((e.clientX - r.left) / r.width > 0.5 ? "drop-after" : "drop-before");
      return;
    }
    var line = e.target.closest(".board-row");
    if (line) { line.classList.add("drop-into"); aim(line, e.clientX); }
  });
  board.addEventListener("drop", function (e) {
    if (!dragged) return;
    e.preventDefault();
    var mark = board.querySelector(".drop-before,.drop-after,.drop-into,.drop-gap");
    if (mark) {
      var moving = layout.splice(find(dragged), 1)[0];
      delete moving.col;
      if (mark.dataset.gap !== undefined) {
        var g = Number(mark.dataset.gap);
        layout.forEach(function (b) { if (b.row >= g) b.row++; });
        moving.row = g;
        layout.push(moving);
      } else if (mark.dataset.row !== undefined) {
        moving.row = Number(mark.dataset.row);
        moving.col = dropCol;
        var line = layout.filter(function (b) { return b.row === moving.row; }), st = starts(line);
        line.forEach(function (b) { b.col = st[b.id]; });
        var at = layout.findIndex(function (b) { return b.row === moving.row && st[b.id] >= dropCol; });
        if (at < 0) {
          at = layout.length;
          for (var k = layout.length - 1; k >= 0; k--) if (layout[k].row === moving.row) { at = k + 1; break; }
        }
        layout.splice(at, 0, moving);
      } else {
        var target = find(mark.dataset.id);
        moving.row = layout[target].row;
        layout.splice(target + (mark.classList.contains("drop-after") ? 1 : 0), 0, moving);
      }
      layout = normalize(layout);
      save();
    }
    dragged = null;
    render();
  });
  board.addEventListener("dragend", function () { if (dragged) { dragged = null; render(); } });

  var toggle = document.getElementById("board-edit");
  var controls = document.getElementById("controls");
  if (controls) controls.hidden = false;
  if (toggle) {
    toggle.addEventListener("click", function () {
      editing = !editing;
      toggle.textContent = editing ? "Terminé" : "Personnaliser";
      toggle.setAttribute("aria-pressed", String(editing));
      var overview = document.getElementById("tab-overview");
      if (editing && overview) overview.checked = true;
      render();
    });
  }
  render();
})();
