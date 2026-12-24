# PonderIn

**Learn a language by speaking it, with an app that learns how you learn.**

PonderIn is a mobile app (Flutter, Android first) for learning vocabulary and
grammar. Its goal is a tutor that listens to you answer aloud, gets better at
understanding your answers, and adapts lessons and exercises to the words you
already know and to the points where you struggle.

> **Where it stands.** PonderIn is a side project under active development,
> built with AI agents. Delivery is staged: **V1** is a fully offline app with
> no AI and no account; **V2** brings back accounts and AI features; **V3**
> adds subscription tiers. Current status: [`PROJECT_STATUS.md`](PROJECT_STATUS.md)
> and the [release roadmap](docs/release-roadmap.md).

## Why PonderIn

- **Answer aloud, hands-free if you like.** A quiz card is read to you; you
  answer by voice and the next card follows, without touching the screen.
- **Speech recognition that knows what to expect.** The app knows the
  expected word and its accepted variants, so it checks your answer against
  them instead of transcribing free speech. Several recognition engines (the
  phone's recognizer and Whisper running on the device) run side by side and
  the first validated answer wins. A speech lab ([`tool/stt_lab`](tool/stt_lab/README.md))
  replays real recordings, noise and echoes through the Android emulator's
  microphone to measure and improve recognition.
- **Lessons that follow your vocabulary.** A grammar lesson unlocks once you
  know the vocabulary lists it builds on.
- **Reviews when you are about to forget.** Spaced repetition (FSRS) schedules
  each word in each direction from your own answers.
- **Many languages.** Free word lists for any pair among French, English,
  Italian, German, Spanish and Korean; a guided curriculum for the six
  directions between French, English and Korean (content still in progress);
  the interface in 7 languages.

In V1 the adaptation stays local and rule-based (FSRS schedules, lessons
unlocked by known words, fixed exercises written in advance). V2 brings back
AI; which AI features it includes (for example exercises generated from your
known vocabulary) is still to be decided, see the
[V2 plan](docs/plans/2026-11-29-accounts-ai-v2.md).

## A look at the app

Screens from the current app, in English, rendered by the host test harness
(`test/flows/`) on a 360 × 780 phone layout.

<table>
  <tr>
    <td align="center"><img src="docs/images/readme/path.png" width="240" alt="Home screen: today's activity, the learning path, cards to review and lessons mastered"><br><sub>Your daily path</sub></td>
    <td align="center"><img src="docs/images/readme/review-modes.png" width="240" alt="Review mode picker: answer aloud, hands-free, type the answer, flip flashcards"><br><sub>Four ways to review</sub></td>
    <td align="center"><img src="docs/images/readme/answer-aloud.png" width="240" alt="Voice quiz: the word hello, 'say it in Korean' and a microphone button"><br><sub>Answer aloud</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/readme/vocabulary-list.png" width="240" alt="A starter vocabulary list, English to Korean, with free practice"><br><sub>Vocabulary lists</sub></td>
    <td align="center"><img src="docs/images/readme/lessons.png" width="240" alt="Grammar lessons unlocked once their vocabulary is known"><br><sub>Lessons unlocked by known words</sub></td>
    <td align="center"><img src="docs/images/readme/lesson.png" width="240" alt="A grammar lesson on Korean subject and object particles, with an example"><br><sub>A grammar lesson</sub></td>
  </tr>
</table>

## How it is built

PonderIn is built mostly by AI agents (Claude Code and Codex). The human role
is to own the plan, the decisions and the quality bar; the process is designed
so that a change can merge **without a human code review**, because the
safeguards are mechanical and independent:

- **Fail fast.** Every pull request runs the host test suites (Flutter and
  Deno), the SQL tests, static analysis, the coverage floors and the
  documentation checks; a red check blocks the merge, and a change that
  touches code without updating its documentation is rejected. The local
  Supabase stack runs on backend changes and every night; the Android E2E
  tests (Patrol) that need an account run on demand; those of a journey with
  no network, of the reminders and of interrupted hands-free sessions run every
  night and when a pull request touches the app or its assets.
- **Test coverage as a gate.** Two test pyramids, app and backend: 2,065
  Flutter and Deno tests per run, plus SQL tests, a local Supabase stack and
  device E2E tests. App line coverage is **91.3 %** (both figures from
  13 December 2026); CI fails below **90 %**.
- **Tests measured by behaviour.** A catalogue of 292 user-visible V1
  behaviours ([`docs/tests/behaviours.md`](docs/tests/behaviours.md), 13
  December 2026), each with a risk level and, when tested, the tests that
  prove it, is checked on every pull request. **94.8 %** of the behaviours
  already delivered are verified or have a known defect recorded by a test,
  and CI requires 90 % in each feature (three features listed with a floor);
  some are still untested or provable only on a device, but CI allows no
  high-risk behaviour marked untested.
- **Review by independent agents.** Up to five reviewer profiles (product,
  code quality, correctness, security, AI instructions), chosen by the files the pull request
  changes, its size and the sensitive areas it touches, read the diff without
  the author's context, on both Claude and Codex (one of them can be enough
  for a very small change outside those areas). A pull request merges only
  after two clean passes in a row on the same commit, recorded in a review
  table that a CI check reads. The reviewers are measured too:
  [what Claude and Codex report, and a first count of which Codex findings
  deserved to block](docs/ai-review-measured.md).

| | |
|---|---|
| Test strategy | [`TESTS.md`](TESTS.md) |
| Live test dashboard | <https://lampeb.github.io/PonderIn/tests/> |
| Pull request review process | [`docs/pr-validation.md`](docs/pr-validation.md) |
| AI review, measured | [`docs/ai-review-measured.md`](docs/ai-review-measured.md) |
| Decision log | [`docs/decisions/`](docs/decisions/README.md) |

**Stack:** Flutter/Dart · Riverpod · go_router · Drift (SQLite) · FSRS ·
on-device Whisper (whisper.cpp) · easy_localization · Patrol (E2E) ·
Supabase (accounts, sync and Edge functions: still in the current code, left out
of V1).

## Build and contribute

Installation, commands, the repository tour and the house rules are in
[`docs/SETUP.md`](docs/SETUP.md).

## License

Source available, all rights reserved: you may read the code on GitHub, but
not copy, reuse or republish it without written permission. See
[`LICENSE.md`](LICENSE.md).
