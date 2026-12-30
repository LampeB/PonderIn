---
status: accepted
date: 2026-12-29
owners: [Thomas]
supersedes: []
---

# Decision — the pond charter, in 13 PRs

## Context

Thomas validated a new visual charter, the pond, on 23 December (v7), then
postponed it to V2 on 24 December. On 29 December he asked for a design audit.
It found that the home screen is flat (blocks at 1.2 to 1 against the
background, statistics that look like buttons, three taps before the first
card), that 10 of the 16 V1 screens are still in the old style, and that the v7
plan redid neither the home screen, the lesson, the profile nor the first launch.

Thomas first chose to complete the charter (v8: five layout rules, ten screens
added or changed), then, among three ways to start, to carry out its 13 PRs one
after the other without a pause for his feedback between them.

## Decision

1. The [pond charter](../design/charte-etang.md) is the visual target of the app.
   It takes over from V3 "Card trail" screen by screen.
2. The work starts now, which ends the postponement of 24 December. The 13 PRs
   follow the order of the charter, one at a time, each reviewed and merged
   before the next one starts.
3. The charter changes the look and the layout. Product rules (lesson
   prerequisites, FSRS, no account in V1, no generated content) stay, unless a
   later decision says otherwise.

## Consequences

- During the series, `main` mixes both styles. Each PR leaves a working app, and
  nothing is removed before its replacement is there.
- Thomas sees the result late: a defect of the shared bases (PR 2 and 3) can
  spread to several screens before he reports it.
- Behaviours that change are tested and updated in the same PR.
- **Not decided**: whether the V1 release waits for the end of the series. The
  [roadmap](../release-roadmap.md) does not change.

## References

- [Pond charter](../design/charte-etang.md)
- [V3 — Card trail](../design/v3-card-trail.md), what the app shows today
