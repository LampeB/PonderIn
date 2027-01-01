# Preload gate

**Status: 🟢 decided**

## On the pond — 2027-01-01 (pond charter, PR 13)

The opening is the page of the first launch without its card: icon, name,
sentence, then the line "Preparing your cards" and its bar at the bottom. The
skeleton described below is gone: the bar alone moves. A first launch stops on
[its own screen](onboarding.md) before the preparation; the opening comes back
after Start.

## V3 implementation — 2026-09-29

`SplashScreen` waits for authentication to be restored then, for a
signed-in user, for the local profile then `seedStarterListsProvider` before opening the home screen (a preparation still running after 20 s opens it anyway, OFF-08). The
"do not navigate before the real state" contract is therefore delivered. The visual does
not yet reflect each real sub-step. Since V1-24 (20 December 2026), a
failed preparation stays on this screen with a message and « Réessayer »
(OFF-09); an offline design of the screen is still to do.

**2026-10-02 — the screen must never look frozen** (user feedback:
"nothing moves so it looks like it's frozen"). The progress bar is
indeterminate (no more fixed 62 %, the real progress is unknown) and the
plateau skeleton "breathes" (opacity 0.55 ↔ 1, ~1.1 s).

## Decided (user, 2026-07 then reconfirmed 2026-08-06)
- Dedicated screen BEFORE the home screen, which only disappears when loading
  is fully finished — the home screen arrives complete, never lists that
  reorder before your eyes

## Proposed — not yet vetted (Claude)
- Visual: waveform pattern + progressive status line
  ("Synchronising…" → "Preparing your path…"), no bare spinner
  — **mocked up 2026-08-21** in the playground (dark gradient background,
  animated waves, 3 status lines in sequence, transition to
  the home screen once "loaded")
- >8 s → retry button; offline → cached data + banner
  *(not mocked up — no failure/offline simulation in the demo)*
- Warm resumes: no gate

Links: [[course-home]]
