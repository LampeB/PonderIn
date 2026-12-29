---
status: accepted
date: 2026-12-13
owners: [Thomas]
---

# Decision — notes for one engine in the reviewer profiles

> **Partly superseded** on 29 December 2026 by the
> [Claude only decision](2026-12-29-claude-only-reviews.md): Codex is an option, so
> the regular comparison of the two engines stops. The two fields stay.

## Context

Fifth and last PR of the dynamic review plan Thomas validated on 12 December,
after the [AI instructions reviewer](2026-12-13-ai-instructions-reviewer.md).
The same profile, run on Claude and on Codex, does not miss the same defects
([measures](../ai-review-measured.md)). On 12 December Thomas validated notes
for each engine from the first comparison of the two; since then, each thread
pasted them by hand into the instructions of each pass.

## Decision

1. **Two fields in each reviewer profile** of `.codex/agents/`:
   `claude_notes`, for the Claude reviewer only, and `codex_notes`, for the
   Codex reviewer only. They start with the notes of 12 December (translated
   from French), the same in the five profiles.
2. **Each engine is given only its own notes as instructions, from `main`.** The session gives
   each Claude sub-agent the `developer_instructions`, then the
   `claude_notes`. The Codex launcher removes both fields from the profile it
   puts in the prompt and adds the `codex_notes` after the pass instructions.
   Only the instructions are kept apart: the diff of a PR that changes
   `.codex/` may still show the other engine's notes, as content to review.
3. **The notes follow the comparison of the two engines**, every 10 merged
   PRs or once a month if that comes first: it proposes notes for the engine
   that missed a family of defects, and Thomas validates each change. A note
   that has not helped for two comparisons is removed. (Thomas's rules for his
   project, the plan he validated on 12 December, its question 4 on the
   cadence and its risk "notes that pile up", and the comparison of
   12 December; recorded here because the repository had no trace of them.)

## Consequences

- The notes are versioned and reviewed like the profiles: a PR that changes
  them needs the AI instructions/configuration reviewer.
- The launcher reads only two forms of each field (`""`, or `"""` lines
  around the notes, without a backslash or a bare carriage return) and stops
  the pass otherwise.
- Decided in the same PR: any `.mcp.json` needs the AI instructions reviewer,
  and `tool/test_codex_review.py` is a sensitive zone. `.codex/`, `.claude/`
  and `.agents/` count at the root only; none lies deeper, and a test fails as
  soon as one does.

## References

- [`docs/pr-validation.md`](../pr-validation.md), "Notes for one engine"
- [`tool/codex-review.sh`](../../tool/codex-review.sh)
