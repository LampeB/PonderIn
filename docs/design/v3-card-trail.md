# V3 — Card trail

**Status: replaced by the [pond charter](charte-etang.md) on 1 January 2027; kept
for its fixes and its known limits.**

This note is the versioned reference of the V3 design. The Flutter code and this
note describe what is really delivered; the HTML prototype of the plateau is
only used to discuss the visual intent.

> **29 December 2026**: the [pond charter](charte-etang.md) replaces this design
> screen by screen, in 13 PRs. The last one removed the V3 style from the code.

## Intent

V3 is a calm pond environment: dark green background, slow ripples,
paper surfaces, DM Serif Display typography for titles, Space Grotesk
for body text, Space Mono for labels and Noto Serif KR for Korean.

The metaphor must not turn the whole application into a collection of
cards:

| Intent | Intended V3 treatment |
| --- | --- |
| Open a destination | short dive/zoom from the selected element |
| Review a vocabulary series | fixed flashcard stack, flip then swipe |
| Go deeper into a lesson example | contextual popup, without losing the reading |
| Read a lot of content | reduced, explicitly announced scrolling |

The detailed rule remains [interaction-language.md](map/interaction-language.md).

## V3 slice currently delivered

| Step | Screen / code | State |
| --- | --- | --- |
| Preload | `SplashScreen` | on the pond since 1 January (PR 13); waits for authentication to be restored then for the local seed before leaving the screen |
| Entry | `FirstLaunchScreen` | added on 1 January by the pond charter, PR 13; `WelcomeScreen` and `AuthScreen` wait for V2, in the colours of the pond |
| Home | `TodayScreen` | replaced on 30 December by the [pond charter](charte-etang.md), PR 4: one card, one tap; it also replaces the Today's path screen |
| List/prerequisite | `ListDetailScreen` | replaced on 31 December by the [pond charter](charte-etang.md), PR 9: words with their state, one button to study, an edit mode; the lists screen too |
| Configuration | `PrepareSessionScreen` | same PR: list, mode, number of cards, direction on one screen, instead of the general set-up and the plateau's sheet |
| Grammar configuration | `StartSessionScreen` | replaced on 31 December by the pond charter, PR 6: lesson, mode, number of cards on one screen; the lesson itself too |
| Review | `QuizScreen` in flashcards or hands-free | replaced on 31 December by the pond charter: cards, written quiz and summary in PR 7, voice and hands-free in PR 8 |
| Progress | `PondScreen` | the tab was replaced on 31 December by the pond charter, PR 10: one leaf per word and per rule; `StatsScreen` was replaced the same day by My sessions, PR 11 |
| Profile and settings | `ProfileScreen`, `VoiceSettingsScreen` | replaced on 31 December by the pond charter, PR 11: Me and its pages |

The functional entry points of this slice are therefore continuous. This does not
mean that the exit definition of the complete V0 loop is met
(see `../v0-daily-loop-plan.md`).

### Integration fixes — 27 November 2026

> The plateau, the Today's path screen and the free practice sheet named below
> were replaced on 30 December; their rules on failed or loading counts,
> independent entries and announced scrolling still hold on the new screens.

- After comparison, the user confirms the three-choice sheet for
  the plateau's free practice. Its contract is in
  [free-practice.md](map/free-practice.md). The full configurator remains
  the one used by lessons and the other existing entries.

- A list detail shows and edits both languages in their order
  `langA` → `langB`. Themed suggestions use this same pair
  for their context, their query and adding the variants.
  Add and Edit wait for the confirmed pair; their write checks it
  again in the SQLite transaction and edits both variants atomically.
  A change of pair or account keeps the typed text and invites the user to
  reopen the form. The title, fields and actions of both dialogs
  scroll together with the shared signal. "Done" and the small labels of the
  detail use an ink suited to the theme; required fields are translated.
  Suggestions that replace the pair are disabled while it is being saved.
  The results of adding, editing and of the suggestions sheet stay
  attached to their own route. An import opened on top stays visible;
  the modal waits to become current again before applying its closing.
- The bidirectional choice uses "Both directions" for every pair. Old
  summaries, which do not keep both language codes, show
  the list's relative direction instead of claiming FR/KR.
- The suggestions context is loaded only when they are requested, through a grouped query bounded
  by the service limits. A multiple add keeps the refused words in
  the selection, shows the successful additions and offers the subscription screen
  when the local quota is reached; it does not silently close the sheet.
  Opening Add for manual entry does not observe all the list's
  variants. The context checks the form's account and pair.
  The detail, the preview and the lab share a reactive projection of
  concepts/variants per list, bounded to the account and the canonical identity.
  Scrolling always builds rows on demand; a foreign
  write does not trigger a separate query for each mounted word.
- A lesson's practice button passes its exact rule and pair to the
  configurator, which keeps them in the quiz. A French lesson must
  never switch into the Korean curriculum.
- Flashcards keep swiping and also offer two localised grading
  buttons, accessible by keyboard and screen readers.
  The review button pairs a contrasting text and background in both
  themes.
- The number chosen for a review of due cards serves as a cap.
  The session does not repeat a card to fill the remaining slots.
- The plateau distinguishes available and acquired words/lists. The absence of due
  cards does not prove that an activity is complete: the path shows a recommendation
  without a fake completion counter or an estimate of new words.
  A loading or failed counter does not count as zero: the plateau, the path
  and the configurator distinguish these states, offer a local retry on
  failure, and keep the independent entries to lists and lessons.
  The options of the language pickers use the autonyms of the shared
  helper, including in the list creation form; instructions
  written in the interface language keep their translated names.
  The free practice sheet also keeps the due counter, while loading or
  in error, distinct from a confirmed zero. The retry stays next to the failed
  source even if another playable source is chosen. The cards of that
  other source can still be started.
  Reading the lists follows these states too: its failure does not suggest
  creating a first list and does not produce word/list counters at zero.
  The plateau and the path offer its retry; the confirmed due reviews
  and the independent entries stay usable while it is unavailable.
  The lesson counters also wait for a confirmed catalogue and progress,
  with loading, error and retry distinct from a zero. The plateau reads these
  two light sources without triggering the evaluation of prerequisites or exercises.
  The Lessons entry stays accessible while its metrics are down.
- The lesson configurator signals scrolling as soon as it opens when its
  content overflows, including in landscape with doubled text. The quantity choice
  and the start stay accessible in the three V0 locales.
- The plateau's paper sheets use an explicit ink in both
  themes. Ripples stop with reduced motion or an
  inactive subtree; the routeless course prototype is removed.
- The verdict of the spoken modes keeps its colour backgrounds, with contrasting
  text and reminder; the written quiz shows its own on the card since 31 December.
  "Continue" is a focusable button: a second Enter activation after
  the answer moves the review on. The pair of a new free list
  is remembered without changing the guided context chosen in the header.

- The bootstrap stays observed above the router: a cold import and a
  change of header pair also trigger local seeding. The import
  can move forward as soon as the local identity is known, before the remote profile.
- Sign-in and restoration can use the local identity when
  the remote profile is unavailable. A failed refresh keeps the
  last enriched profile of the active account, including the chosen name, the streak and
  the subscription. Only a successful read with no row triggers a conditional
  creation. A concurrent creation is read back and kept; an old
  response cannot enrich another account or a closed session.
  A temporary failure to renew the token keeps the local session;
  a sign-out event from the SDK is still applied normally.
- The initial link and its first repetition in the stream are only handled
  once; links opened afterwards stay available.
  With accounts, `app_links` is the sole owner of the delivery of custom
  links. The concurrent handling by the Flutter embedding is disabled so
  that a raw URI does not replace the import route. V1 declares no custom
  link at all (V1-05, [native boundary](../decisions/2026-12-19-v1-native-boundary.md)):
  CI checks the merged Android manifests and the Info.plist of the built
  iOS application.
  Turning accounts on does not bring links back: V2 adds the declarations
  back only if it keeps the links (V2-02, V2-16).
- After a cold import, Back from the list leads to the library.
  After a link opened inside the application, it returns to the entry screen.
- The two entries for preparing a list from the daily path
  push the library onto the stack: its Back button returns to the path.
- Two successive imports each keep their result in their route.
  A covered import waits to become visible again before opening its detail
  or showing its error; it neither replaces nor pops the next import.
- The pair and mode sheets use the shared scroll signal
  when a choice overflows their surface, visible as soon as they open with doubled
  text in landscape. Reset errors distinguish network and rate limiting;
  other failures use a neutral text, without concluding that the address
  does not exist.
- The reset dialog puts its title, its field and its actions in a
  signalled scrolling surface. The actions stay reachable at 568 × 320,
  doubled text and a 180-pixel keyboard, in the three V0 locales.
- Each quiz route owns its session: opening a quiz from the detail
  of an import replaces neither the cards, nor the score, nor the pause of the
  covered quiz. Only the visible route can listen. A closing waiting
  for audio to stop waits to get its own route back before popping it.
- The sign-up and sign-in actions of the welcome screen, then the form
  submission, are buttons reachable with Tab and Enter.
- The background of the welcome screen's sign-in button is explicit in both
  themes: the light ink no longer sits on a translucent white background in dark
  theme. Since 31 December the list has no footer controls; in its edit mode,
  each word has one focusable 48-pixel button, named in the three locales with
  the word concerned; its menu edits, deletes and moves the word. The preview
  of an existing empty list invites the user to add words to that list.
- Authentication errors are translated in the interface from
  language-independent patterns (credentials, username/e-mail already used,
  confirmation, rate limiting, network). A raw provider message is not
  shown. Review counters show playable cards: a concept
  due in both directions represents two cards, not two words.
  The sign-in error text, the form validations and the reset
  send action reach 4.5:1 on their rendered surfaces in both
  themes. The error ink and its inverse contrast are suited to the theme;
  an accent hue used as a background is not used directly for small text.
- A technical failure reading the cards shows a generic
  FR/EN/KO message; its detail stays reserved for debug diagnostics. The Back button
  is focusable and returns to the original screen with Tab then Enter. The
  dedicated messages for an account change and for written grammar stay distinct.
  This boundary also covers exceptions after the cards are selected,
  while they are enriched in SQLite or while grammar loads. An
  old load that fails cannot replace a more recent session.
  In a both-directions session, the playable cards of the healthy direction stay
  available if the other read fails. If no card remains after
  enrichment and a read has failed, the quiz shows the loading
  error rather than a claimed empty state.
- The lesson detail hints and the translations in the summary of a lesson
  reach at least 4.5:1 on their actually rendered surface, in both
  themes; the contrast takes the ink and the tinted background into account.
  List group titles meet the same threshold. The explanation
  of a rule limited to writing stays readable without being affected by the opacity of its
  disabled voice option.
  The shell's offline status keeps its orange background with dark text
  and icon; the rendered text measurements reach 4.5:1 in both
  themes. These fixes do not declare the V3 migration of the shell finished.
- The streak compares calendar dates, including on days of 23 or
  25 hours. The end of a quiz and social tracking use the same computation.
  The captured day is recorded with the history in a local transaction,
  then replayed at start-up and on reconnection until the server acknowledges it. A
  second quiz on the same day shares this entry. If the local write fails,
  the score stays shown but the day and its reminder are not marked
  as persisted, and the summary says that part of the session is not saved.
  An answer that cannot be saved (storage full) is told once during the
  session, which goes on, and again on the summary (LIFE-16). History older than SQLite 14 is kept without
  inferring its old time zone.
- At the summary, the quiz captures the account, the results and the calendar day. Its
  SQLite history stays recorded when the user leaves the summary or
  restarts a quiz while the list name or the mastery is being read.
  If the account is still signed in, the streak uses the quiz's end day,
  even when the profile read crosses midnight. A profile date
  that is already more recent is preserved. The client sends the account and the day to
  `record_study_day`; the server keeps these days idempotently
  and recomputes the streak in the same transaction, even when an older
  day arrives after the next one. The best record reached is kept.
  The displayed number is computed on the device from the confirmed chain
  and the local days, offline too, and is 0 after a missed day
  ([decision of 4 December 2026](../decisions/2026-12-04-offline-streak.md)).
- The summary signals its scrolling before the first gesture when its content
  overflows the screen; "Restart" and "Back" stay reachable with doubled text.
- The sheet of an example follows the same principle: title, translation and close
  scroll together with a visible signal when overflowing. The
  deepening label wraps if needed; closing the sheet
  restores the lesson's position.
- The splash skeleton adapts to landscape. The splash and the verdict can
  scroll when the height or enlarged text requires it, with a scroll
  signal; "Continue" stays reachable at 320 × 568, doubled text.
- The summary of a lesson also scrolls with an explicit signal at 320 × 568,
  doubled text. Until 31 December it was a preview with its own practice button.
- The configurator's start button keeps a minimum of 52 pixels and
  grows with its label; the footer reserves its real height. The text
  "Start · 100 cards" stays whole at 320 × 568 and doubled text,
  without covering the content, then starts the chosen quantity.
- In the lesson reader, an available height below 400 pixels
  or a text enlarged by at least 50 % puts the buttons ("Previous", "Next",
  practice) in the signalled scroll of the part, under its text.
  The content keeps a reading area in the shell in landscape with doubled
  text; horizontal swipe, "Previous"/"Next" and practice stay active.
- The titles of the configurator and the list detail are part of the scrolling
  content: their height follows large fonts and long names, without
  being clipped by the app bar. The Back or Close controls of the
  list/lesson/configuration flows expose a localised label to screen readers.
- A missing prerequisite uses the catalogue's localised label. A resolved
  list keeps its name, even if its statistics are not available;
  no technical identifier is shown to the learner.
- The sheet counts the playable cards for the chosen source, pair and direction
  before enabling the start. A pool that became empty on loading
  offers "Try again" or "Back", without producing a summary at zero.
- The title and the words of the preview share a signalled, lazy scroll.
  The signal updates after loading or resizing without a gesture.
- The partial DE/ES/IT/JA locales use the French fallback strings
  when their copy is missing, through the shared localisation configuration.
  This does not count as a full translation of these flows outside V0.

## Known limits to fix before calling V3 complete

1. **Localisation.** The texts of the plateau, path, welcome/auth and splash,
   as well as the exit controls, go through the FR/EN/KO translations.
   The audit of the other review flows is still to complete before the V0 delivery.
2. **Themes.** The entries, the list and the review canvas support both
   themes, and so does every screen since 1 January (pond charter, PR 13).
3. **Stacks outside the quiz.** The sheet/stack ornaments of the old home screens
   are removed. The tilted physical stack stays reserved for the cards and the
   written quiz.
4. **Dive and scroll.** The `DiveInPage` transition covers the
   grammar reader, not all V3 destinations. Today, Prepare a session, the
   Path and the hangul exercise signal their scrolling.
5. **Lessons.** The reader exists, but the complete V0 lesson (validated pages,
   example popup, ungraded echo, reviewed KO→FR content) is not finished.
6. **Visual tests.** The tests cover behaviours and routes, not
   a screenshot/golden validation of the V3 rendering in both themes and three
   locales. Regression tests nevertheless check Today and Prepare a session at 320 × 568,
   doubled text, in French, English and Korean.

## Sources and code

- Shared palette: `lib/core/theme/pond_palette.dart`.
- Today: `lib/presentation/screens/home/today_screen.dart`; Path:
  `lib/presentation/screens/grammar/path_screen.dart`; water and ripples:
  `lib/presentation/widgets/pond_water.dart`.
- Review: `lib/presentation/screens/quiz/quiz_screen.dart`, with
  `flashcard_study.dart`, `typing_study.dart`, `voice_study.dart`,
  `hands_free_study.dart` and `quiz_summary.dart` beside it.
- HTML preview of the plateau: `mockups/v3-home-plateau-preview.html`.

When a PR of the series migrates a screen, it follows the
[pond charter](charte-etang.md) and the decisions in
[map/](map/app-map.md), not old prototypes.
