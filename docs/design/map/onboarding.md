# Onboarding (first launch)

**Status: 🟢 first launch screen in the app (1 January 2027); the steps below
stay 🟠 proposed**

## In the app (pond charter, PR 13)

- `FirstLaunchScreen` (`/first-launch`): icon, name, one sentence, the two
  languages with one link to change them, Start. No account, no other step.
- It shows while nothing was started on the phone: `firstLaunchProvider` reads a
  saved mark, then the work the database holds. Until Start, no starter list is
  prepared.
- Start goes through the [opening](preload-gate.md), then to the Path on the
  alphabet for a learner of Korean, to Today for the others.
- Rules and tests: OFF-01 to OFF-04 in
  [behaviours.md](../../tests/behaviours.md).

## Decided (user)
- (nothing explicitly)

## Proposed — not yet vetted (Claude)
- Pace step: new-word budget (relaxed ~4 / normal ~8 / intense ~12)
- Starting point step: "I'm a beginner → A1" or "I know the basics → placement
  test" (reuses the level test)
- Add other languages later through the header chip (same component)

## To decide 🔴
- The budget values (4/8/12); whether placement is needed during onboarding or
  only from the locked levels

Links: [[level-test]] · [[course-home]] · [[multi-language]]
