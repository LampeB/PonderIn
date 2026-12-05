// The overview of the test dashboard as a board of blocks the reader moves, sizes, renames, adds and
// removes ("Personnaliser"), and the colour theme of the page. Both are kept in this browser only.
// Adapted from the dashboard files Thomas provided (board.js, themes.css). Plan:
// docs/plans/2026-12-05-dashboard-widgets.md and 2026-12-05-dashboard-generic-widgets.md. Inlined in the page by tool/test_dashboard.py; the pure
// layout functions are tested by tool/test_test_dashboard_board.mjs (node --test).
(function () {
  "use strict";

  var WIDTHS = { third: "⅓", half: "½", two: "⅔", full: "Pleine" };
  var SPAN = { third: 2, half: 3, two: 4, full: 6 };
  var ID = /^b[a-z0-9]{1,12}$/;

  function uid() { return "b" + Math.random().toString(36).slice(2, 9); }
  function own(table, key) { return typeof key === "string" && Object.prototype.hasOwnProperty.call(table, key); }

  // A block that became a generic block (`renamed`, RENAMED in test_dashboard.py): its new type, its
  // settings on top of the preset's
  function rename(b, renamed, options) {
    if (!b || typeof b !== "object" || !renamed || !own(renamed, b.type)) return b;
    var r = renamed[b.type], out = {}, opts = {};
    Object.keys(b).forEach(function (k) { out[k] = b[k]; });
    if (b.opts && typeof b.opts === "object") Object.keys(b.opts).forEach(function (k) { opts[k] = b.opts[k]; });
    Object.keys(r.opts || {}).forEach(function (k) { opts[k] = r.opts[k]; });
    // the old block's defaults, where the reader chose nothing (or a value the block no longer has)
    var spec = options && own(options, r.type) ? options[r.type] : {};
    Object.keys(r.defaults || {}).forEach(function (k) {
      var known = own(spec, k) && spec[k].values.some(function (v) { return v[0] === opts[k]; });
      if (!own(opts, k) || !known) opts[k] = r.defaults[k];
    });
    out.type = r.type;
    out.opts = opts;
    return out;
  }
  // A saved layout, kept only where it still makes sense: known block types (or empty spaces), each block
  // once but generic ones (`multi`), unique ids, a known width, a number for the row. An empty board stays
  // empty; a saved layout with nothing usable left gives the default layout.
  function load(saved, defaults, known, options, renamed, multi) {
    if (Array.isArray(saved) && !saved.length) return [];  // the reader removed every block
    var list = Array.isArray(saved) ? saved : defaults, types = {}, ids = {};
    list = list.map(function (b) { return rename(b, renamed, options); }).filter(function (b) {
      if (!b || typeof b !== "object" || !(own(known, b.type) || b.type === "spacer")) return false;
      if (b.type !== "spacer" && types[b.type] && (multi || []).indexOf(b.type) < 0) return false;
      types[b.type] = true;
      return true;
    });
    if (!list.length) list = defaults;
    return normalize(list.map(function (b, i) {
      var id = ID.test(b.id) && !own(ids, b.id) ? b.id : uid();
      ids[id] = true;
      return {
        id: id, type: b.type, width: own(SPAN, b.width) ? b.width : "full",
        row: typeof b.row === "number" && isFinite(b.row) ? b.row : i,
        col: typeof b.col === "number" && isFinite(b.col) ? Math.max(0, Math.min(5, Math.floor(b.col))) : undefined,
        title: typeof b.title === "string" ? b.title.slice(0, 80) : "",
        opts: cleanOpts(b.type, b.opts, options)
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
  // the free room on each side of every block, on the line of the grid it shows on: a block that wrapped
  // under the others of its row (see starts) only has the blocks of its own line as neighbours
  function room(blocks) {
    var st = starts(blocks), line = 0, cursor = 0, lineOf = {}, out = {};
    blocks.forEach(function (b) {
      if (st[b.id] < cursor) line++;
      lineOf[b.id] = line;
      cursor = st[b.id] + SPAN[b.width];
    });
    blocks.forEach(function (b) {
      var left = 0, right = 6, start = st[b.id], end = start + SPAN[b.width];
      blocks.forEach(function (o) {
        if (o === b || lineOf[o.id] !== lineOf[b.id]) return;
        if (st[o.id] < start) left = Math.max(left, st[o.id] + SPAN[o.width]);
        else right = Math.min(right, st[o.id]);
      });
      out[b.id] = [start > left, end < right];
    });
    return out;
  }
  // the name a default block is seen under: its preset for a generic block (the block it was before it
  // became generic, or its own name), else its type
  function seenAs(d) { return typeof d.preset === "string" ? d.preset : d.type; }
  // blocks the reader has never been offered (not in `seen`) join a saved board once, each on a new row at
  // the end, with its default width and settings; a block the reader removed after seeing it stays removed.
  // a block of the preset's type shows what the preset shows (a setting left out is its default, a setting
  // without effect is not compared): a list of seen blocks that was lost must not bring a preset back twice
  function holds(layout, d, options) {
    var spec = (options || {})[d.type] || {};
    function value(opts, k) {
      return own(opts || {}, k) ? opts[k] : (spec[k] || {}).default;
    }
    var names = Object.keys(spec).concat(Object.keys(d.opts || {})).filter(function (k) {
      return !own(spec, k) || relevant(spec, k, d.opts);
    });
    return layout.some(function (b) {
      return b.type === d.type && names.every(function (k) { return value(b.opts, k) === value(d.opts, k); });
    });
  }
  function arrive(layout, defaults, seen, multi, options) {
    layout = layout.slice();
    var have = {}, row = rows(layout).length;
    layout.forEach(function (b) { have[b.type] = true; });
    defaults.forEach(function (d) {
      var generic = (multi || []).indexOf(d.type) >= 0;
      if (seen.indexOf(seenAs(d)) >= 0 || (!generic && have[d.type]) || (generic && holds(layout, d, options))) return;
      var opts = {};
      Object.keys(d.opts || {}).forEach(function (k) { opts[k] = d.opts[k]; });
      layout.push({ id: ID.test(d.id) && at(layout, d.id) < 0 ? d.id : uid(), type: d.type,
        width: own(SPAN, d.width) ? d.width : "full", row: row++, title: "", opts: opts });
      have[d.type] = true;
    });
    return normalize(layout);
  }
  // what a visit does with a saved board: blocks never offered join it (an empty board stays empty), and the
  // reader has now seen every block of this page, on top of those seen before (an older page on the same
  // site must not forget newer blocks); `changed` says whether the board has to be saved again. Known limit:
  // an older page still open that saves the board drops blocks it does not know, which then count as seen,
  // and the settings it does not know. The list holds the blocks seen by the name they were offered under
  // (`seenAs`): a generic block's type is never kept, so that a later preset of it still arrives. A list kept
  // when generic blocks were seen by type gets, for such a type, the presets this page has of it; a block of
  // the saved board that is not generic, under the name it was saved with, counts as seen
  function upgrade(saved, layout, seenStored, firstBlocks, defaults, known, multi, options) {
    var seen = [], before = layout.length;
    (Array.isArray(seenStored) ? seenStored.filter(function (t) { return typeof t === "string"; }) : firstBlocks)
      // (a generic block of the saved board says nothing of its type's other presets)
      .concat(Array.isArray(saved) ? saved.map(function (b) {
        return b && typeof b.type === "string" && (multi || []).indexOf(b.type) < 0 ? b.type : "";
      }) : [])
      .forEach(function (t) {
        var names = (multi || []).indexOf(t) >= 0
          ? defaults.filter(function (d) { return d.type === t; }).map(seenAs) : [t];
        names.forEach(function (n) { if (n && seen.indexOf(n) < 0) seen.push(n); });
      });
    if (Array.isArray(saved) && saved.length) layout = arrive(layout, defaults, seen, multi, options);
    var all = seen.slice();
    defaults.map(seenAs).concat(Object.keys(known).filter(function (t) { return (multi || []).indexOf(t) < 0; }))
      .forEach(function (t) { if (all.indexOf(t) < 0) all.push(t); });
    return { layout: layout, seen: all, changed: layout.length !== before };
  }
  // whether a block can go to the row above, and below: not when alone in the first or the last row
  function canMove(layout, id) {
    var b = layout[at(layout, id)];
    if (!b) return [false, false];
    var alone = layout.filter(function (x) { return x.row === b.row; }).length === 1;
    var last = Math.max.apply(null, layout.map(function (x) { return x.row; }));
    return [!(alone && b.row === 0), !(alone && b.row === last)];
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

  // a block's saved settings, kept only where the block has that setting and the value is one of its values
  function cleanOpts(type, opts, options) {
    var spec = options && own(options, type) ? options[type] : {}, out = {};
    if (!opts || typeof opts !== "object") return out;
    Object.keys(spec).forEach(function (name) {
      var value = own(opts, name) ? opts[name] : undefined;
      if (spec[name].values.some(function (v) { return v[0] === value; })) out[name] = value;
    });
    return out;
  }
  // which of a block's marked elements its settings hide. Each entry: { show: {name: value},
  // atleast: {name: number}, items: [names] }, as read from data-show-*, data-atleast-* and data-item-*,
  // in page order. `show` and `atleast` hide what does not match; then each `limit` keeps the first n of its
  // items still shown. Returns one boolean per entry (true: hidden), and per limit whether nothing is left.
  // mirrors decide() in tool/test_dashboard.py, which writes the default settings into the page
  function decide(entries, spec, opts) {
    function value(name) { return own(opts || {}, name) ? opts[name] : spec[name].default; }
    var hidden = entries.map(function (e) {
      return Object.keys(e.show || {}).some(function (n) {
        return own(spec, n) && String(e.show[n]).split(" ").indexOf(value(n)) < 0;
      })
        || Object.keys(e.atleast || {}).some(function (n) { return own(spec, n) && e.atleast[n] < Number(value(n)); });
    });
    var empty = {};
    Object.keys(spec).forEach(function (name) {
      if (spec[name].kind !== "limit") return;
      var cap = value(name) === "all" ? Infinity : Number(value(name)), kept = 0;
      entries.forEach(function (e, i) {
        if ((e.items || []).indexOf(name) < 0) return;
        if (!hidden[i] && kept >= cap) hidden[i] = true;
        if (!hidden[i]) kept++;
      });
      empty[name] = kept === 0;
    });
    return { hidden: hidden, empty: empty };
  }
  function at(layout, id) { return layout.findIndex(function (b) { return b.id === id; }); }
  // a block one column left or right; the others of its row keep the columns they stand at
  function nudge(layout, id, step) {
    var i = at(layout, id);
    if (i < 0) return layout;
    var line = layout.filter(function (b) { return b.row === layout[i].row; }), st = starts(line);
    line.forEach(function (b) { b.col = st[b.id]; });
    layout[i].col = Math.max(0, Math.min(6 - SPAN[layout[i].width], st[id] + step));
    return layout;
  }
  // a dragged block dropped: { gap: r } a new row before row r; { row: r, col: c } into the free space of row r
  // from column c; { beside: id, after: bool } next to another block, in its row
  function drop(layout, id, target) {
    var i = at(layout, id);
    if (i < 0 || target.beside === id) return layout;
    var moving = layout.splice(i, 1)[0];
    delete moving.col;
    if (typeof target.gap === "number") {
      layout.forEach(function (b) { if (b.row >= target.gap) b.row++; });
      moving.row = target.gap;
      layout.push(moving);
    } else if (typeof target.row === "number") {
      moving.row = target.row;
      moving.col = target.col;
      var line = layout.filter(function (b) { return b.row === moving.row; }), st = starts(line);
      line.forEach(function (b) { b.col = st[b.id]; });
      var k = layout.findIndex(function (b) { return b.row === moving.row && st[b.id] >= target.col; });
      if (k < 0) {
        k = layout.length;
        for (var j = layout.length - 1; j >= 0; j--) if (layout[j].row === moving.row) { k = j + 1; break; }
      }
      layout.splice(k, 0, moving);
    } else {
      var t = at(layout, target.beside);
      if (t < 0) { layout.splice(i, 0, moving); return layout; }
      moving.row = layout[t].row;
      layout.splice(t + (target.after ? 1 : 0), 0, moving);
    }
    return normalize(layout);
  }

  // a menu shows only where it changes the card: `when` names the values of other settings it needs
  function relevant(spec, name, opts) {
    var when = spec[name].when || {};
    return Object.keys(when).every(function (other) {
      var value = own(opts || {}, other) ? opts[other] : spec[other].default;
      return when[other].indexOf(value) >= 0;
    });
  }
  var api = { rename: rename, seenAs: seenAs, relevant: relevant, load: load, normalize: normalize, rows: rows, starts: starts, moveRow: moveRow, cleanOpts: cleanOpts, decide: decide, arrive: arrive, upgrade: upgrade, canMove: canMove, room: room, nudge: nudge,
    drop: drop, SPAN: SPAN };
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
      // as the example: light or dark on data-theme, a named theme on data-palette over its base
      var root = document.documentElement, option = picker.options[picker.selectedIndex];
      var base = value === "light" || value === "dark" ? value : (option && option.dataset.base) || "";
      if (base) root.dataset.theme = base; else delete root.dataset.theme;
      if (base && base !== value) root.dataset.palette = value; else delete root.dataset.palette;
      store(THEME_KEY, value);
    });
  }

  // ---------- board ----------
  var board = document.getElementById("board");
  var source = document.getElementById("board-default");
  if (!board || !source) return;
  var LAYOUT_KEY = "ponderin-tests:layout";
  var DEFAULT = JSON.parse(source.textContent);
  var optionsSource = document.getElementById("board-options");
  var OPTIONS = optionsSource ? JSON.parse(optionsSource.textContent) : {};
  var renamedSource = document.getElementById("board-renamed");
  var RENAMED = renamedSource ? JSON.parse(renamedSource.textContent) : {};
  var MULTI = (board.dataset.multi || "").split(" ").filter(Boolean);
  // a block's card: the one in the page, or for a generic block the template that holds every variant
  var statics = Object.create(null), names = Object.create(null);
  board.querySelectorAll("[data-block]").forEach(function (el) {
    statics[el.dataset.block] = el;
    var h = el.querySelector("h2");
    names[el.dataset.block] = el.dataset.name || (h ? h.textContent : el.dataset.block);
    el.remove();
  });
  MULTI.forEach(function (t) {
    var tpl = document.getElementById("block-" + t), card = tpl && tpl.content.querySelector("[data-block]");
    if (card) statics[t] = card;
    // a generic block left out of the default layout still has its name (the « Ajouter » bar)
    if (card && !names[t]) names[t] = card.dataset.name || t;
  });
  var editing = false;
  var SEEN_KEY = "ponderin-tests:seen";
  var saved = read(LAYOUT_KEY);
  var layout = load(saved, DEFAULT, statics, OPTIONS, RENAMED, MULTI);
  var visit = upgrade(saved, layout, read(SEEN_KEY), (board.dataset.firstBlocks || "").split(" "),
    DEFAULT.filter(function (d) { return own(statics, d.type); }), statics, MULTI, OPTIONS);
  layout = visit.layout;
  // a board saved before blocks became generic is saved again under their new type
  if (visit.changed || (Array.isArray(saved) && saved.some(function (b) { return b && own(RENAMED, b.type); })))
    store(LAYOUT_KEY, layout);
  store(SEEN_KEY, visit.seen);

  function save() { store(LAYOUT_KEY, layout); }
  // a screen reader hears where a moved or resized block now stands
  var status = document.createElement("p");
  status.setAttribute("role", "status");
  status.className = "sr-only";
  board.parentNode.insertBefore(status, board.nextSibling);
  function announce(id) {
    var i = find(id);
    if (i < 0) return;
    var b = layout[i], line = layout.filter(function (x) { return x.row === b.row; });
    status.textContent = nameOf(b) + " : rangée " + (b.row + 1) + ", colonne " + (starts(line)[id] + 1)
      + ", largeur " + WIDTHS[b.width];
  }
  function find(id) { return at(layout, id); }
  function nameOf(b) { return b.title || (b.type === "spacer" ? "Espace vide" : autoName(b)); }
  // the title a block shows when the reader gave it none: a generic block's says what its settings show
  function autoName(b) {
    var h = statics[b.type] && statics[b.type].querySelector("h2");
    if (!h) return names[b.type];
    var holder = document.createElement("div");
    holder.appendChild(h.cloneNode(true));
    apply(holder, b);
    return holder.textContent.trim() || names[b.type];
  }
  // a card's title: the reader's, else the card's own, its variants as the settings say (see apply)
  function heading(card, b) {
    var h = card.querySelector("h2");
    if (h && b.title) h.textContent = b.title;
  }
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
    // only the grip drags: a drag that starts in the title field selects its text
    var grip = document.createElement("span");
    grip.className = "grip";
    grip.draggable = true;
    grip.title = "Glisser pour déplacer";
    grip.textContent = "⠿";
    bar.appendChild(grip);
    var input = document.createElement("input");
    input.type = "text";
    input.maxLength = 80;
    input.value = b.title;
    input.placeholder = b.type === "spacer" ? "Espace vide" : autoName(b);
    input.setAttribute("data-title", "");
    bar.appendChild(input);
    var widths = document.createElement("span");
    widths.className = "bwidths";
    Object.keys(WIDTHS).forEach(function (w) {
      var el = button({ "data-width": w, "aria-pressed": String(w === b.width) }, "", WIDTHS[w]);
      if (w === b.width) el.className = "on";
      widths.appendChild(el);
    });
    bar.appendChild(widths);
    if (b.width !== "full") {
      var left = button({ "data-nudge": "-1" }, "", "←");
      var right = button({ "data-nudge": "1" }, "", "→");
      left.disabled = !room[0];
      right.disabled = !room[1];
      bar.appendChild(left);
      bar.appendChild(right);
    }
    var up = button({ "data-row-move": "-1" }, "", "↑"), down = button({ "data-row-move": "1" }, "", "↓");
    var can = canMove(layout, b.id);
    up.disabled = !can[0];
    down.disabled = !can[1];
    bar.appendChild(up);
    bar.appendChild(down);
    bar.appendChild(button({ "data-remove": "" }, "", "✕"));
    name(bar, b);
    return bar;
  }
  // the labels of a block's controls, which carry its name (set again after a rename)
  function name(bar, b) {
    var n = nameOf(b);
    bar.querySelectorAll("input,button,select").forEach(function (el) {
      var label = el.hasAttribute("data-opt") ? n + " : " + el.getAttribute("data-label")
        : el.hasAttribute("data-title") ? "Titre de " + n
        : el.dataset.width ? n + " : largeur " + WIDTHS[el.dataset.width]
        : el.dataset.nudge ? n + (el.dataset.nudge === "-1" ? " : une colonne à gauche" : " : une colonne à droite")
        : el.dataset.rowMove ? n + (el.dataset.rowMove === "-1" ? " : rangée au-dessus" : " : rangée en dessous")
        : "Retirer " + n;
      el.setAttribute("aria-label", label);
      if (el.tagName === "BUTTON") el.title = label;
    });
  }
  // a block's settings, applied to its card: the variants and list items they keep, the note when none is left
  function apply(card, b) {
    var spec = own(OPTIONS, b.type) ? OPTIONS[b.type] : null;
    if (!spec) return;
    var marked = [], entries = [];
    card.querySelectorAll("*").forEach(function (el) {
      var e = { show: {}, atleast: {}, items: [] }, any = false;
      Array.prototype.forEach.call(el.attributes, function (a) {
        var m = /^data-(show|atleast|item)-([a-z]+)$/.exec(a.name);
        if (!m) return;
        any = true;
        if (m[1] === "show") e.show[m[2]] = a.value;
        else if (m[1] === "atleast") e.atleast[m[2]] = Number(a.value);
        else e.items.push(m[2]);
      });
      if (any) { marked.push(el); entries.push(e); }
    });
    var result = decide(entries, spec, b.opts);
    // a card is built again for each change of its settings: what they hide goes
    marked.forEach(function (el, i) { if (result.hidden[i]) el.remove(); else el.hidden = false; });
    card.querySelectorAll("[data-none]").forEach(function (el) { el.hidden = !result.empty[el.dataset.none]; });
  }
  // a block's card from its template: its title, then its settings applied
  function cardOf(b) {
    var card = statics[b.type].cloneNode(true);
    heading(card, b);
    apply(card, b);
    return card;
  }
  function showRelevant(row, b) {
    var spec = OPTIONS[b.type];
    row.querySelectorAll("select[data-opt]").forEach(function (select) {
      select.parentNode.hidden = !relevant(spec, select.getAttribute("data-opt"), b.opts);
    });
  }
  function optionsBar(b) {
    var spec = own(OPTIONS, b.type) ? OPTIONS[b.type] : null;
    if (!spec) return null;
    var row = document.createElement("div");
    row.className = "bopts";
    Object.keys(spec).forEach(function (name) {
      var label = document.createElement("label"), select = document.createElement("select");
      label.textContent = spec[name].label + " ";
      select.setAttribute("data-opt", name);
      select.setAttribute("data-label", spec[name].label);
      spec[name].values.forEach(function (v) {
        var o = document.createElement("option");
        o.value = v[0];
        o.textContent = v[1];
        select.appendChild(o);
      });
      select.value = own(b.opts || {}, name) ? b.opts[name] : spec[name].default;
      label.appendChild(select);
      row.appendChild(label);
    });
    name(row, b);
    showRelevant(row, b);
    return row;
  }
  function blockEl(b, start, room) {
    var wrap = document.createElement("div");
    wrap.className = "slot w-" + b.width + (b.type === "spacer" ? " spacer" : "");
    wrap.dataset.id = b.id;
    if (b.width !== "full") wrap.style.setProperty("--c", start + 1);
    if (editing) {
      wrap.appendChild(editBar(b, room));
      var opts = b.type === "spacer" ? null : optionsBar(b);
      if (opts) wrap.appendChild(opts);
    }
    if (b.type === "spacer") {
      var hole = document.createElement("div");
      hole.className = editing ? "spacer-edit" : "spacer-gap";
      if (editing) hole.textContent = "Espace vide";
      wrap.appendChild(hole);
    } else {
      wrap.appendChild(cardOf(b));
    }
    return wrap;
  }
  function gap(r) {
    var el = document.createElement("div");
    el.className = "row-gap";
    el.setAttribute("aria-hidden", "true");  // a drop target only: the keyboard uses ↑ ↓
    el.dataset.gap = r;
    el.textContent = "Nouvelle rangée";
    return el;
  }
  // The control to focus again after a render: the same one in the same block, else that block's title
  // field, else the first button of the add bar. A render replaces every control of the board.
  // from the control the reader used, not document.activeElement: Safari does not focus a clicked button
  function focusKey(el) {
    if (!el || !board.contains(el)) return null;
    var slot = el.closest(".slot"), sel = null;
    ["data-width", "data-nudge", "data-row-move", "data-title", "data-reset"].forEach(function (a) {
      if (!sel && el.hasAttribute(a)) sel = "[" + a + (el.getAttribute(a) ? '="' + el.getAttribute(a) + '"' : "") + "]";
    });
    return { id: slot ? slot.dataset.id : null, sel: sel };
  }
  function refocus(key) {
    if (!key) return;
    var slot = key.id ? board.querySelector('.slot[data-id="' + key.id + '"]') : null;
    var el = key.sel ? (slot || board).querySelector(key.sel) : null;
    if (!el || el.disabled) el = slot ? slot.querySelector("[data-title]") : null;
    if (!el) el = board.querySelector(".addbar button");
    if (el) el.focus();
  }
  function render(key) {
    board.classList.toggle("editing", editing);
    board.textContent = "";
    var all = rows(layout);
    all.forEach(function (blocks, r) {
      if (editing) board.appendChild(gap(r));
      var line = document.createElement("div");
      line.className = "board-row";
      line.dataset.row = r;
      var st = starts(blocks), free = room(blocks);
      blocks.forEach(function (b) { line.appendChild(blockEl(b, st[b.id], free[b.id])); });
      board.appendChild(line);
    });
    if (!editing) {
      if (!all.length) {
        var empty = document.createElement("p");
        empty.className = "muted";
        empty.textContent = "Tableau vide : « Personnaliser » permet d’ajouter des blocs ou de revenir à la disposition de départ.";
        board.appendChild(empty);
      }
      return;
    }
    board.appendChild(gap(all.length));
    var add = document.createElement("div");
    add.className = "addbar";
    var label = document.createElement("span");
    label.className = "muted small";
    label.textContent = "Ajouter un bloc";
    add.appendChild(label);
    var present = layout.map(function (b) { return b.type; });
    Object.keys(statics).filter(function (t) { return present.indexOf(t) < 0 || MULTI.indexOf(t) >= 0; }).forEach(function (t) {
      add.appendChild(button({ "data-add": t }, "Ajouter " + names[t], "+ " + names[t]));
    });
    add.appendChild(button({ "data-add": "spacer" }, "Ajouter un espace vide", "+ Espace vide"));
    var reset = button({ "data-reset": "" }, "Revenir à la disposition de départ", "Disposition de départ");
    reset.className = "reset";
    add.appendChild(reset);
    board.appendChild(add);
    refocus(key);
  }

  board.addEventListener("click", function (e) {
    var t = e.target.closest("button");
    if (!t || !editing) return;
    var slot = t.closest(".slot"), i = slot ? find(slot.dataset.id) : -1, key = focusKey(t);
    if (t.dataset.width && i >= 0 && own(SPAN, t.dataset.width)) layout[i].width = t.dataset.width;
    else if (t.dataset.nudge && i >= 0) layout = nudge(layout, layout[i].id, Number(t.dataset.nudge));
    else if (t.dataset.rowMove && i >= 0) layout = moveRow(layout, layout[i].id, Number(t.dataset.rowMove));
    else if (t.hasAttribute("data-remove") && i >= 0) {
      // focus goes to the next block, else the one before, else the add bar
      var next = layout[i + 1] || layout[i - 1];
      key = next ? { id: next.id, sel: "[data-title]" } : { id: null, sel: null };
      layout.splice(i, 1);
      layout = normalize(layout);
    } else if (t.dataset.add) {
      var kind = t.dataset.add;
      if (kind !== "spacer" && !own(statics, kind)) return;
      var added = { id: uid(), type: kind, width: kind === "spacer" ? "third" : "full", title: "", opts: {},
        row: rows(layout).length };
      layout.push(added);
      key = { id: added.id, sel: "[data-title]" };
    } else if (t.hasAttribute("data-reset")) layout = load(null, DEFAULT, statics, OPTIONS, RENAMED, MULTI);
    else return;
    save();
    render(key || { id: null, sel: null });
    if (i >= 0 && (t.dataset.width || t.dataset.nudge || t.dataset.rowMove)) announce(slot.dataset.id);
  });
  // a new title changes the block in place: rebuilding the board here would lose the reader's place
  board.addEventListener("change", function (e) {
    var t = e.target, slot = t.closest(".slot"), i = slot ? find(slot.dataset.id) : -1;
    if (i >= 0 && t.hasAttribute("data-opt")) {
      // a setting changes the card in place, like a title: the reader stays on the menu
      var opts = {};
      Object.keys(layout[i].opts || {}).forEach(function (k) { opts[k] = layout[i].opts[k]; });
      opts[t.getAttribute("data-opt")] = t.value;
      layout[i].opts = cleanOpts(layout[i].type, opts, OPTIONS);
      save();
      var card = slot.querySelector("[data-block]");
      if (card) card.replaceWith(cardOf(layout[i]));
      // a generic block's title follows its settings: the labels of its controls too
      name(slot.querySelector(".bbar"), layout[i]);
      name(slot.querySelector(".bopts"), layout[i]);
      showRelevant(slot.querySelector(".bopts"), layout[i]);
      var title = slot.querySelector("[data-title]");
      if (title) title.placeholder = autoName(layout[i]);
      return;
    }
    if (i < 0 || !t.hasAttribute("data-title")) return;
    var b = layout[i];
    b.title = t.value.trim().slice(0, 80);
    save();
    var card = slot.querySelector("[data-block]");
    if (card) card.replaceWith(cardOf(b));
    name(slot.querySelector(".bbar"), b);
    if (slot.querySelector(".bopts")) name(slot.querySelector(".bopts"), b);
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
    if (!editing) return;  // links and text keep their usual drag outside "Personnaliser"
    var el = e.target.nodeType === 1 ? e.target : e.target.parentElement, w = el && el.closest(".slot");
    if (!w || !el.classList.contains("grip")) { e.preventDefault(); return; }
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
      var target = mark.dataset.gap !== undefined ? { gap: Number(mark.dataset.gap) }
        : mark.dataset.row !== undefined ? { row: Number(mark.dataset.row), col: dropCol }
        : { beside: mark.dataset.id, after: mark.classList.contains("drop-after") };
      layout = drop(layout, dragged, target);
      save();
    }
    var moved = mark ? dragged : null;
    dragged = null;
    render();
    if (moved) announce(moved);
  });
  board.addEventListener("dragend", function () { if (dragged) { dragged = null; render(); } });

  var toggle = document.getElementById("board-edit");
  var controls = document.getElementById("controls");
  if (controls) controls.hidden = false;
  if (toggle) {
    toggle.addEventListener("click", function () {
      editing = !editing;
      toggle.textContent = editing ? "Terminé" : "Personnaliser";
      var overview = document.getElementById("tab-overview");
      if (editing && overview) overview.checked = true;
      render();
    });
  }
  render();
})();
