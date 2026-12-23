# Content pipeline (generation by agent)

**Status: 🟢 principle decided · 🟠 units proposed** ·
docs: `../../content-roadmap.md` (inventory of gaps + units U1-U9) ·
`../../seed-content-authoring.md` (format contract) ·
skill: `.agents/skills/seed-content/SKILL.md` ·
agent: `seed-content-author`

## Decided (user, 2026-08-08)
- The missing content (the post-A1 cliff) is mapped into units that can be
  ordered from a dedicated agent: skill + agent + flow documented
- Adding a language later = ordering the units (vocab layer,
  grammar curriculum) from the agent — no manual format work
- **Style of examples and sentences to build: usable when travelling /
  in real conversation**; absurd Duolingo-style sentences are
  banned, including in the grammar drills

## Proposed — not yet vetted (Claude)
- Split into U1-U9 and target sizes per level (~8-10 lists × 18-20
  words + ~2 grammar groups) — see `content-roadmap.md`
- Schema prerequisites P1-P3 (`level` tags on lists, `group` on
  rules, slot for lesson texts) before the A2 content
- Order: U6 (Latin restaging) + U3 (missing examples) first,
  then A2 (U2+U5), then polish (U4/U8/U9)

## To decide 🔴
- Native review: who, when (it/de/es layers still flagged; fr/en/ko
  cross-reviewed for V1). Lesson texts live in `lesson_pages` (P3, delivered)

Links: [[grammar-flow]] · [[vocab-flow]] · [[course-home]] ·
[[lesson-viewer]] · [[multi-language]]
