# V1 behaviours and their tests

This catalogue is the main test measure of V1: each row is a behaviour that a
user can observe, with its risk, its status and the tests that prove it. It
replaces the feature coverage used before V1
(archived in [docs/archive/tests/feature-coverage.md](../archive/tests/feature-coverage.md)).
The plan that introduced it: [tests by behaviour](../plans/2026-12-02-tests-by-behaviour.md).

Rule: **one behaviour = one action + one observable outcome = at least one
test.** Each row reads "given … when … then …". When a sentence contains
"and" between two outcomes, those are two behaviours.

Out of V1, so absent: accounts and sign-in, social, subscriptions, AI,
synchronisation, link sharing, STT lab.

**Language.** This catalogue was written in French and translated into
English on 9 December 2026. On 12 December the words that
`tool/check-behaviours.ps1` reads were translated too: the risk letters
**H**, **M**, **L** (formerly E, M, F); the proof notes `(part: …)` and
`(revalidation: …)` (formerly `(partie : …)` and `(revalidation : …)`); and
the status notes `reclassified:`, `downgraded:` and `added:` (formerly
`reclassé :`, `rétrogradé :` and `ajouté :`). The check reads the French words
only in the base commit of a PR, never in this file. An interface label is
quoted by its translation key and its English value from
`assets/translations/en.json`, such as `v3.card_knew` ("I knew it"); the
screens and the tests use the key's value in the interface language, often
French in the tests. Test names in the Proof column are
quoted literally and never translated.

## Reading a row

**R** = risk:
- **H** high: data loss, a key feature (hands-free, spaced review) or a V1 release promise;
- **M** medium: annoying if it breaks, but there is a workaround;
- **L** low: comfort.

**Status** (the first symbol of the column counts, the parenthesis is a note):
- ✅ verified: the cited proofs check the whole outcome written in the row, where the row places it (a screen, a saved grade, a relaunch). A chain of tests counts if each link is proved; a test of a pure rule is not enough for a displayed or saved outcome;
- 🟡 partial: only part is verified, the note says what is missing;
- 🐞 known defect: a test records the current behaviour, which is wrong, and points to the V1 batch that will fix it;
- ❌ not tested (searched, nothing found). A probable defect with no test that records it stays ❌, with a note;
- 📵 device only: impossible to prove on the host; the note says where it will be proved (lot E E2E or V1-20 physical acceptance test);
- ⏳ not shipped yet: the test comes with the feature; the note says which one.

**Proof**: one or more `folder/file#fragment` references.
`folder/file` is the path under `test/`, without `_test.dart`. The fragment is
a literal piece of the title of a `test`, `testWidgets` or `group` call (a
title split over two lines reads as one piece; an interpolation
`$x` stays as it is, so cite a piece without it). One test may prove several
behaviours; tests are not renamed.

Two other references exist for what the host cannot prove (22 December 2026):
- `` `patrol_test/file#fragment` ``: a test on an emulator. `file` is the path
  under `patrol_test/`, without `_test.dart` and outside `helpers/`; the
  fragment is a piece of the title of a `patrolTest` or `isolatedPatrolTest`
  call, not of a `group`. The check only sees that the test exists and is not skipped:
  a PR does not run every emulator test, and those of `patrol_test/accounts/`
  (outside V1, no proof here) run in no nightly suite, so the PR that first cites one links
  to a run where it passed;
- `` `docs/tests/v1-acceptance#ID` ``: the result of a test on a phone, in the
  [acceptance sheet](v1-acceptance.md). `ID` is the behaviour's own ID, and its
  row there must hold `OK`, the date, the device and the full id of the
  tested commit. It proves a ✅ or a 🟡, never a 🐞.

**Level** (Thomas's rules of 6 and 8 December): a behaviour is proved
at the lowest level that can prove it (Unit, then Widget, Data,
Flow, E2E on an emulator; Golden above them, as on the test page; the phone
acceptance sheet last). That proof
carries no note. A higher proof says right after its reference
what it adds ([revalidations](../plans/2026-12-07-revalidations.md) plan):
- `` `widget/x#fragment` (part: what it proves on top) `` when it
  proves another part of the "then" (for example the rule in Unit, the screen
  in Widget, or the screen in Widget, the real query in Data): it counts;
- `` `flows/x#fragment` (revalidation: the same check, redone in the context of this level) ``
  when it redoes the same check higher up: it does not count in
  the measures.

A note is written as shown, lower case, with no space before the colon. A
proof above the lowest level without one of these notes is
refused in CI, as is a note on the lowest level, a malformed note
or one that does not directly follow its proof, or a row whose
proofs all carry a note. A reason contains at least one letter or digit outside HTML entities (not only spaces, entities such as `&nbsp;`, punctuation or invisible characters) and contains neither a parenthesis nor `<br>`. A duplicate, which checks
nothing more, and an off-topic test are not cited. On a 🐞 row, the
test that pins the defect counts: a passing test, lower down or off topic,
is not cited.

A proof made on a device completes a proof the row already has under `test/`,
it does not replace it: on a PR, a row proved by a host test at base keeps one,
a row proved on an emulator is not left with the acceptance sheet alone,
and a row that cited a proof does not become 📵 or ❌ without one, unless its
status note gives a new "downgraded: <reason>" (the old proof proved nothing,
or the phone test failed since).

## The CI check

`tool/check-behaviours.ps1` reads this file on every PR and every push to
`main`. It fails if:
- a proof reference does not find its file, its fragment is shorter than 12 characters, or no active test title contains it (comments, strings, tests marked `skip:`, those of a group marked `skip:` and those of a file marked `@Skip` or `@TestOn` do not count); the path must be a plain path under `test/` or `patrol_test/` (lowercase, no `..` and no absolute path);
- a proof cites the acceptance sheet and its row there is missing, is another behaviour's, is not `OK`, or lacks a valid date (at the latest tomorrow in UTC, for a tester ahead of it), a device written "phone, Android version" (plus a third part with the word "keyboard" for TYPE-12, "headset" or "car" for HF-25) or a full commit id; on a PR, that commit must also be in the history of the base (a commit of `main`), and the date not before it (one day of margin for the time zone); a row of the sheet with a missing cell, no "action → expected result" (at least 12 characters each), an unknown result, an ID that is no behaviour's or already has a row, or that does not start with `|` in the first column fails too, cited or not, as does a comment or a code block in the sheet;
- a ✅, 🟡 or 🐞 row has no proof, or a ❌ or ⏳ row has one;
- a 🟡, 📵 or ⏳ row has no note in parentheses (what is missing, or where it will be proved);
- a table row does not start with `|` in the first column (indented, quoted with `>`, or without a leading bar), has no valid ID, has a duplicate ID or an unknown status;
- a proof above the behaviour's lowest level has no "(part: <reason>)" or "(revalidation: <reason>)" note, a note is empty (no letter or digit), malformed (any parenthesis right after a proof must be an exact note), placed on the lowest level or does not directly follow its proof (after a `<br>` or a comma), or every proof of a row carries a note, or a proof is outside the pyramid folders (root of `test/`, unit, seed, widget, integration, flows, golden, and `patrol_test/`; for example `helpers/`) (see "Level");
- the number of **H** ❌ behaviours exceeds the script's ceiling.

It also computes the **behaviour coverage**, the main measure:
a behaviour is covered if it is ✅ or 🐞 (a proof shows it, or a test
records its defect with its ticket); ⏳ rows are left out of the count, 🟡,
❌ and 📵 rows are not covered. Target: 90 %
([plan of 6 December](../plans/2026-12-06-behaviour-coverage-90.md)).

The target applies **to each feature** (each `## n.` section below), not only
to the whole catalogue ([Thomas's decision of 6 December 2026](../decisions/2026-12-06-coverage-by-feature.md)). The script
writes the table by feature in the CI summary and fails when a feature is
below 90 %, unless it is listed in `$BelowTarget` at the top of the script.
That list holds the features that cannot reach 90 % on the host yet, each
with a floor (its current rate) and the reason: none today (22, bundled content, left it with CONT-04). A listed feature may not fall below its floor, and must leave the list as soon
as it reaches 90 %. Once the first numbered section begins, a row outside
one is refused, as is a feature number given to two sections. On a PR, the
list may not grow, a floor may not go down and the 90 % target may not be
lowered against the base. Merging or removing a feature section is not
checked by the script: review checks it, and the rows of a removed section
keep their coverage rules above. The line coverage of each feature's code is printed
next to it by `tool/feature_line_coverage.py`, from
[`feature-code.toml`](feature-code.toml) (displayed, not blocking yet; see
[writing tests](writing-tests.md#11-coverage-rules)).

On a PR, it also compares with the base (and fails if the base cannot be found):
a row covered (✅ or 🐞) at base stays in the catalogue and stays
covered, unless its note gives a new "downgraded: <reason>" (the reason
already written at base for that row does not count; a gain elsewhere
does not excuse a loss; removing a covered row therefore needs a decision
by Thomas and a change to the check; moving to ⏳ needs a new
"reclassified: <reason>"). A row counted but not covered
(🟡, ❌, 📵) cannot disappear; it leaves the count only by moving to ⏳
with a new "reclassified: <reason>": the rate does not rise by shortening
the list. The ceiling cannot rise, it must equal the real number of H ❌,
and an H ❌ behaviour at base can neither disappear nor move to M, L, 📵
or ⏳ without a proof, except with a new "reclassified: <reason>" (a decision by
Thomas, visible in the review). A negated note ("not downgraded", "non-downgraded",
"no added") or one without a reason does not count. A new H behaviour found later may enter
as ❌ and raise the ceiling by one, only if its note says "added:" and
why. Likewise, an existing row whose proof turns out to prove nothing (a row
that cited a proof at base: ✅, 🟡 or 🐞) may move to ❌ and raise the ceiling by one if its note gives a new "downgraded: <reason>".
So every test that takes an H out of ❌ lowers the
ceiling in the same PR. It drops to zero at the end of lot B of the plan. The script
writes the table by risk in the CI summary: that is where the
up-to-date figures are.

`tool/test-check-behaviours.ps1` replays in CI, before the check, each of
the workarounds found in review: each must be refused. It also checks the
per-feature rules (a feature below the target, a listed feature below its
floor or at the target, a list that grows or a floor that goes down).

What the script does not see: whether a cited test really checks the whole
written outcome, or whether a row moves from ✅ to 🐞 (both stay covered).
Review checks that (open the cited test for each row that
changes), and mutation tests (lot D) will measure it on the core logic.
That a covered row stops being covered, it does see (see above).

## 1. Data: app upgrade

| ID | Given → when → then | R | Status | Proof |
|---|---|---|---|---|
| UPG-01 | Database of each released version (1, 2, 10 to 16) → the updated app opens → no error, database at version 17 | H | ✅ (3 to 9 only existed on the multi-language branch squashed into 931913d, never released: Thomas's decision of 3 December) | `integration/database_upgrade#an old database opens at the current schema`<br>`integration/database_upgrade#a version 17 file opened by an older build keeps every row` |
| UPG-02 | Old database with lists → upgrade → same lists, same names, same pair | H | ✅ | `integration/database_upgrade#an upgraded database keeps its lists, names and pair` |
| UPG-03 | Old database with words and variants → upgrade → same words, same variants | H | ✅ | `integration/database_upgrade#an upgraded database keeps its words and variants` |
| UPG-04 | Old database with FSRS progress → upgrade → same review dates and same states | H | ✅ | `integration/database_upgrade#an upgraded database keeps review dates and FSRS states` |
| UPG-05 | Old database with history → upgrade → same past sessions | H | ✅ | `integration/database_upgrade#an upgraded database keeps past study sessions` |
| UPG-06 | Old database with grammar progress → upgrade → same rule mastery | H | ✅ | `integration/database_upgrade#an upgraded database keeps grammar rule mastery` |
| UPG-07 | Old database → upgrade → no starter list seeded twice | H | ✅ | `integration/database_upgrade#starter lists seeded before an upgrade are not seeded twice` |
| UPG-08 | Migration that fails midway → relaunch → the original database is intact | H | ✅ | `integration/database_upgrade#an upgrade that fails midway leaves the old database intact`<br>`integration/database_upgrade#an app killed right after the upgrade commits still opens` |
| UPG-09 | Settings saved by an old version → upgrade → same settings | M | ✅ (every setting of the Settings and Notifications screens, the default pair in its oldest two-key form, read back by the real providers; the interface language, saved by `easy_localization` under its own `locale` key, is not in that test: the journeys flow starts from a saved `locale` and finds the whole interface in that language, through the flow app's localisation set up as in `PonderInLocalization`) | `integration/settings_upgrade#settings saved by an older version are the same`<br>`flows/interface_language_journeys_flow#from the first launch leaves no French interface` (part: the saved interface language restored at launch) |

## 2. Data: relaunch and interruption

| ID | Given → when → then | R | Status | Proof |
|---|---|---|---|---|
| LIFE-01 | A list created → close and reopen the app → the list is there | H | ✅ | `flows/relaunch_flow#a new list, its words, a finished session and its review`<br>`patrol_test/offline/no_network#what was made with no network is there` (part: a new process of the real app, with no network) |
| LIFE-02 | Words added → reopen → the words are there | H | ✅ | `flows/relaunch_flow#a new list, its words, a finished session and its review`<br>`patrol_test/offline/no_network#what was made with no network is there` (part: a new process of the real app, with no network) |
| LIFE-03 | A finished session → reopen → it is in the history | H | ✅ | `flows/relaunch_flow#a new list, its words, a finished session and its review`<br>`patrol_test/offline/no_network#what was made with no network is there` (part: a new process of the real app, with no network) |
| LIFE-04 | Graded cards → reopen → same review dates | H | ✅ | `flows/relaunch_flow#a new list, its words, a finished session and its review`<br>`patrol_test/offline/no_network#what was made with no network is there` (part: a new process of the real app, with no network) |
| LIFE-05 | A streak of N days → reopen the same day → streak of N | H | ✅ (V1-03, V1-04: the streak counts the study days kept on the device for the local profile, so a relaunch shows the same streak; V1 keeps no server chain) | `flows/relaunch_flow#a 4-day streak is still 4 days after a relaunch` |
| LIFE-06 | Theme, language, audio, reminders, direction chosen → reopen → same choices | M | ✅ (audio is checked through the voice speed) | `unit/settings/settings_provider#loads the saved theme on build`<br>`unit/settings/settings_provider#loads saved values on build`<br>`unit/providers/default_pair_provider#migrates a complete legacy`<br>`flows/relaunch_flow#the theme, language, voice speed, reminder and direction` (part: the language and the reminder read back with the other choices after the relaunch) |
| LIFE-07 | First launch done → reopen → the starter lists are not created again | H | ✅ | `flows/relaunch_flow#starter lists are not seeded again` |
| LIFE-08 | A starter word changed by the learner → reopen → the change stays | H | ✅ | `flows/relaunch_flow#starter lists are not seeded again` |
| LIFE-09 | A starter list deleted → reopen → it does not come back | H | ✅ | `flows/relaunch_flow#starter lists are not seeded again` |
| LIFE-10 | 3 cards graded out of 10 → the app is killed → the 3 grades are kept (V1-08) | H | ✅ | `flows/killed_app_flow#three cards graded then the app killed` (part: the session screen writes each grade before the app is killed)<br>`integration/progress_repository#three Good ratings keep the learned interval on SQLite readback` |
| LIFE-11 | Interrupted session → reopen → it does not appear as a finished session | M | ✅ | `flows/killed_app_flow#three cards graded then the app killed` |
| LIFE-12 | Import in progress → the app is killed → no half-created list | H | ✅ | `flows/killed_app_flow#an import killed midway leaves no half-created list` |
| LIFE-13 | List deletion in progress → the app is killed → the list is whole or deleted, never half | H | ✅ | `flows/killed_app_flow#a list deletion killed midway leaves the list whole or` |
| LIFE-14 | New version of the bundled content → launch → the starter lists are completed | M | ✅ (fixed on 21 December, V1-15: each pair records the content version it was seeded with, and a higher registry `version` tops it up once more; CI keeps the publishing rule against the PR base, content changed = version raised by one; a word added beside an existing one in the same language reaches new installs only) | `flows/content_update_flow#a new content version adds its new word` (part: a real relaunch, the new word shown at the end of the list)<br>`integration/seed_starter_lists#a pair seeded with an older content version is topped up once` |
| LIFE-15 | New content version → launch → words changed by the learner are not overwritten | H | ✅ | `flows/content_update_flow#keeps the words the learner rewrote or deleted`<br>`flows/content_update_flow#a relaunch with the same content version changes nothing` |
| LIFE-16 | Storage full → a write fails → message, and nothing already saved is lost | M | ✅ (a grade, a word and an import; fixed on 21 December: a grade or an end of session that could not be saved was only logged, it now shows `quiz.session_not_saved`, repeated on the summary, and a refused word shows `common.save_failed` instead of "Error") | `integration/storage_full#storage full: a refused grade is a storage failure`<br>`integration/storage_full#storage full: a refused word leaves no half-added word`<br>`integration/storage_full#storage full: a refused import leaves no list`<br>`flows/storage_full_flow#storage full in a session: the learner is told` (part: the message in the session and on its summary)<br>`flows/storage_full_flow#storage full when the session ends: the summary says so` (part: the message when only the end of the session is refused)<br>`flows/storage_full_flow#storage full while adding a word: the dialog says so` (part: the message in the dialog)<br>`flows/storage_full_flow#storage full while importing: the learner is told` (part: the message on the lists screen) |

## 3. Startup and offline

| ID | Given → when → then | R | Status | Proof |
|---|---|---|---|---|
| OFF-01 | No network, first launch → open → the home screen appears | H | ✅ (V1-04: no account, no Supabase; the local profile is created on the device) | `flows/first_launch_flow#first launch lands on the French to Korean path`, `flows/v1_scope_flow#a first launch without an account opens on the home screen`<br>`patrol_test/offline/no_network#a first launch and a whole journey work` (part: a fresh install in airplane mode, on a real Android system) |
| OFF-02 | First launch → open → no account to create and no sign-in screen (V1-04) | H | ✅ (V1-04: the app opens on the home screen with a new local profile; an old link to the sign-in screens lands on home) | `flows/v1_scope_flow#a first launch without an account opens on the home screen`, `flows/navigation_flow#with no account, the sign-in screens are never shown` |
| OFF-03 | First launch → open → the FR→KO lists are ready | H | ✅ | `flows/first_launch_flow#first launch lands on the French to Korean path`<br>`flows/first_launch_flow#seeds its lists and runs a first ` |
| OFF-04 | For each of the 6 directions → choose it → its starter lists are ready | H | ✅ | `flows/first_launch_flow#seeds its lists and runs a first ` |
| OFF-05 | Full V1 journey → at any moment → no network request | H | ✅ (V1-04 removed the account server, V1-07 ships the fonts: a V1 journey sends no request at all; the Flow test sees only Dart HTTP clients (fonts, `dart:io`), and since V1-17 the emulator counts every packet the app sends, native code included, see `docs/tests/offline-proof.md`; V1-05 removed the store SDK (RevenueCat), and a voice answer is never sent to the cloud recognizer, even online: `quiz_screen` test "V1 voice Course never sends an answer to the cloud recognizer") | `flows/offline_flow#a V1 journey without network sends no request at all`<br>`patrol_test/offline/no_network#a whole journey with the network on asks nothing` (part: no packet from the native code either, on a real Android system) |
| OFF-06 | No network → show the interface → bundled fonts, no download (V1-07) | H | ✅ (V1-07: every interface font ships in `assets/google_fonts/`; `main()` turns runtime fetching off) | `unit/core/theme/bundled_fonts#the app never downloads a font and shows the fonts`<br>`flows/offline_flow#the interface fonts ship with the app and are never` (part: every font painted on a whole journey is found in the assets, none downloaded) |
| OFF-07 | No network → show Hangul → correct glyphs, no boxes | H | ✅ (V1-07: the Korean fonts ship with the app, and Hangul in a Latin style falls back on the bundled Noto Sans KR (`configureBundledFonts`, unit test); every Hangul character of the content of the six directions, Level 0, the translations and the code is in each bundled Korean file (character maps, unit test); the golden captures show the glyphs of the screens they cover; a syllable outside KS X 1001 and the repository's content, typed by the learner, uses the phone's font, see `docs/design/bundled-fonts.md`) | `unit/core/theme/bundled_glyphs#every Hangul character of the content and code is in each Korean`<br>`unit/core/theme/bundled_fonts#loads the bundled Korean font as the Hangul fallback`<br>`flows/offline_flow#the Hangul font ships with the app` (part: a Korean word on a list page is drawn with a bundled Korean font, none downloaded) |
| OFF-08 | Slow preparation → wait → `v3.preparing` ("Preparing your cards") then the home screen, without blocking | H | ✅ | `widget/screens/splash_screen#waits for the local profile and starter content`<br>`widget/screens/splash_screen#a preparation that never ends still opens home` |
| OFF-09 | Failed preparation → show → message and `common.retry` ("Try again") | M | ✅ (V1-24: the splash stays open with `v3.preparing_failed` and `common.retry`; « Réessayer » runs the preparation again and a success opens home. A preparation still running after 20 s opens home, OFF-08) | `widget/screens/splash_screen#a failed preparation shows a message and a retry`<br>`widget/screens/splash_screen#« Réessayer » runs the preparation again and opens home`<br>`widget/screens/splash_screen#two quick taps on « Réessayer » start one preparation`<br>`widget/screens/splash_screen#a local profile that cannot be read also offers a retry`<br>`widget/screens/splash_screen#with accounts, a failed preparation also offers a retry`<br>`widget/screens/splash_screen#with accounts, a local profile that cannot be read offers a retry`<br>`widget/screens/auth_screen#a failed preparation after sign-in opens the splash`<br>`widget/screens/auth_screen#sign-in reads the local profile before the preparation` |
| OFF-10 | No network → the whole app → no "no connection" banner (V1-06) | M | ✅ (V1-06: the shell shows the banner only with accounts (`AppConfig.accountsEnabled`); the banner itself stays tested for V2 with accounts on) | `widget/screens/app_shell#offline: V1 shows no banner, only the content` |
| OFF-11 | No network → the whole app → no text about syncing (V1-06) | M | ✅ (V1-06: without network no screen of the journey, home, the new list, the session, its summary and the list after it, shows a text about syncing; the banner `shell.offline_banner` was the only one) | `flows/offline_flow#without network no screen speaks of synchronisation` |
| OFF-12 | V1 → navigate everywhere → no account, social, subscription, AI or share-link screen (V1-05, V1-06) | H | ✅ (V1-06: the profile has no name, no subscription and no sign-out; the add-word dialog has no AI translation, a list's menu no `list_detail.menu_ai_suggest` ("AI suggestions"), the list of lists no `lists.menu_share_link` ("Share link"); `/social`, `/paywall` and `/import` have no route and show the not-found page; the 4th own list is created, with no subscription offer (no commercial cap: `commercialLimitsProvider`); V1-05: the app declares no `ponderin://` link (no Android intent filter, no iOS URL scheme, checked on the built apps by `tool/check-v1-native-surface.py`) and does not even listen for one; the subscription offer screen left the code with the store SDK) | `flows/v1_scope_flow#a V1 learner finds no sign-out, subscription, AI or`, `flows/v1_scope_flow#a fourth own list is created, with no subscription offer` |

## 4. Home and daily path

| ID | Given → when → then | R | Status | Proof |
|---|---|---|---|---|
| HOME-01 | N cards due → open the home screen → `v3.words_due` ("{count} cards to review") | H | ✅ | `flows/two_directions_flow#two studied directions each keep their own path` (part: the counter shown on the home screen after real sessions)<br>`integration/smart_lists#the path counter follows the active answer variant` |
| HOME-02 | No card due → open → `v3.nothing_due_label` ("NOTHING DUE") | M | ✅ | `widget/screens/v3_home_screen#no card due says there is nothing to review` |
| HOME-03 | M words never seen → open → `v3.new_words` ("{count} new words to discover") | M | ⏳ (reclassified: the label `v3.new_words` ("{count} new words to discover") was removed on 27 November because its number was made up; no count of never-seen words is shipped) |  |
| HOME-04 | Cards due → the daily review (`v3.choose_mode`, "Choose a mode") → the session contains those due cards | H | ✅ | `flows/spaced_review_flow#comes back on the home screen and in the review on its date` (part: the card comes back in the review on the day of its date)<br>`widget/screens/daily_path_screen#passes the active pair into an all-due review session` |
| HOME-05 | `v3.choose_mode` ("Choose a mode") → choose hands-free → the session starts in hands-free | H | ✅ | `flows/hands_free_flow#a hands-free review chosen on the daily path runs to its` |
| HOME-06 | Same for Voice, Write, Cards → the session starts in that mode | H | ✅ | `flows/hands_free_flow#on the daily path starts the review in` |
| HOME-07 | A list studied last → open → `v3.resume_list` ("Continue “{name}”") shows that list | M | ✅ | `integration/quiz_session_history#completed quiz survives` (part: the session read back after reopening the real database)<br>`integration/quiz_session_dao#lists are ranked by their latest session` (part: the ranking by the real SQL query)<br>`unit/providers/order_by_recent_study#studied lists come first`<br>`widget/screens/v3_home_screen#resumes the list studied ` (part: the home screen shows the list to resume) |
| HOME-08 | `v3.resume_list` ("Continue “{name}”") → tap → opens the list shown, not another | M | ✅ | `widget/screens/v3_home_screen#Resume opens the list it names` |
| HOME-09 | Change direction → open the home screen → counters and lists of that direction only | H | ✅ | `flows/two_directions_flow#two studied directions each keep their own path` (part: the home screen shows only the counters of the chosen direction)<br>`widget/screens/v3_home_screen#header switch keeps shared bootstrap subscribed to the new pair`<br>`integration/smart_lists#opposite ordered language pairs do not share` (part: the database keeps the two directions apart) |
| HOME-10 | Two directions studied → switch from one to the other → each keeps its path | H | ✅ | `flows/two_directions_flow#two studied directions each keep their own path` |
| HOME-11 | Streak of N days → open → `v3.streak_days` ("{count} DAYS") | M | ✅ (streak computed on the device) | `flows/streak_flow#four days studied up to yesterday grow to five`<br>`golden/session_golden#a card session runs to its summary` (revalidation: the home screen's streak after a first session, captured) |
| HOME-12 | Daily path prepared → study during the day → the path does not change before the next day | M | ⏳ (reclassified: the daily path is still a live recommendation; the plan frozen at first launch remains to be built, see docs/design/map/app-map.md and daily-chain.md) |  |
| HOME-13 | Reading the due cards fails → open → error message, the rest stays usable | M | ✅ | `widget/screens/v3_home_screen#review counts fail and recover`<br>`widget/screens/home_lesson_availability#Home lesson reads fail and recover` |
| HOME-14 | Reading the lists fails → open → error message | M | ✅ | `widget/screens/home_list_availability#list failure is not empty in` |
| HOME-15 | No list → open → `v3.create_list` ("Create your first list") | M | ✅ | `widget/screens/v3_home_screen#no list offers to create a first list` |
| HOME-16 | Daily path → the review card → choice of the review mode | M | ✅ | `widget/screens/daily_path_screen#passes the active pair into an all-due review session` |
| HOME-17 | Daily path → the practice card, then `course.free_practice` ("Free practice") → my vocabulary | M | ✅ | `flows/first_launch_flow#seeds its lists and runs a first ` |
| HOME-18 | Daily path → the lessons card → the list of lessons (`daily_path.lessons_title`, "Lessons") | M | ✅ | `widget/screens/home_list_availability#list failure is not empty in` |

## 5. Lists

| ID | Given → when → then | R | Status | Proof |
|---|---|---|---|---|
| LIST-01 | `lists.fab_new` ("New list") button → type a name and create → the list appears, 0 words | H | ✅ | `widget/screens/lists_screen#FAB dialog creates a list`<br>`flows/own_list_flow#a new list gets two typed words` (part: the only test that reads "0 words", key `lists.list_word_count_other`, under the created list) |
| LIST-02 | Creation → choose `lists.create_lang_source` ("I speak") and `lists.create_lang_target` ("I'm learning") → the list has that pair | H | ✅ | `widget/screens/lists_screen#free-list pair is remembered` |
| LIST-03 | Empty name → create → refused, nothing created | M | ✅ | `widget/screens/lists_screen#an empty or blank name creates nothing` |
| LIST-04 | Name with emoji, accents or Hangul → create → shown exactly as typed | M | ✅ | `widget/screens/lists_screen#a name with emoji, accents and Hangul` |
| LIST-05 | Name already used → create → two separate lists | L | ✅ | `widget/screens/lists_screen#a name already used creates a second` |
| LIST-06 | Creation fails → create → translated message, nothing created | M | ✅ | `widget/screens/lists_screen#a failed creation keeps the dialog open` |
| LIST-07 | A list → Rename → new name everywhere | M | ✅ | `widget/screens/lists_screen#renaming a list through the tile menu` |
| LIST-08 | A list → Delete then Cancel → nothing deleted | H | ✅ | `flows/list_delete_flow#cancelling a list deletion keeps everything` |
| LIST-09 | A list → Delete and confirm → it disappears | H | ✅ | `widget/screens/lists_screen#deleting a list confirms first` |
| LIST-10 | List deleted → open the other lists → they are intact | H | ✅ | `flows/list_delete_flow#leaves the other lists and their progress intact` |
| LIST-11 | List deleted → open the history → its past sessions remain | M | ✅ | `integration/list_stats#keeps its past sessions in the history` (part: the real deletion in the database keeps the sessions)<br>`widget/screens/profile_stats_screen#a history row shows the list, the mode, the direction` |
| LIST-12 | List deleted → open the home screen → its cards are no longer due | H | ✅ | `integration/list_stats#no longer counts its cards on the home screen` |
| LIST-13 | Lists of several pairs → open My lists → all visible, each with its pair | H | ✅ (wording rewritten on Thomas's decision of 6 December) | `widget/screens/lists_screen#lists of several pairs are all shown` |
| LIST-14 | Add or delete a word → come back → the word count is right | M | ✅ | `integration/vocabulary_repository#deleting 1 of 3 words` |
| LIST-15 | No list → open My lists → `lists.empty_title` ("No lists yet") and a button | L | ✅ | `widget/screens/lists_screen#no list shows the empty state` |
| LIST-16 | Reading fails → open → translated message | M | ✅ | `widget/screens/lists_screen#a failed read shows a translated message` |

## 6. Words

| ID | Given → when → then | R | Status | Proof |
|---|---|---|---|---|
| WORD-01 | A list → Add a word with both fields → the word appears | H | ✅ | `widget/screens/list_detail_screen#adding a word through the dialog` |
| WORD-02 | An empty field → Add → refused | M | ✅ | `widget/screens/list_detail_screen#both empty field errors use` |
| WORD-03 | EN→KO list → open the add dialog → the fields are named English and Korean | M | ✅ | `widget/screens/list_detail_screen#displays and edits ordered` |
| WORD-04 | Hangul, accents, apostrophes → save → identical text (NFC) | H | ✅ (text typed already composed is kept as is, apostrophes included; since V1-09 on 20 December, text pasted in decomposed form is saved in NFC when a word is added, edited or imported, so the same word typed normally is accepted in the quiz and found as a duplicate; Thomas chose to normalise, [ADR of 4 December](../decisions/2026-12-04-word-forms-edits-and-due-day.md); a word saved decomposed before the fix and saved again keeps its progress; words received from a server copy are not normalised yet, V2 sync) | `integration/concept_variant#a pair added in decomposed form is saved composed`, `integration/concept_variant#a variant created or edited in decomposed form is saved composed`, `integration/concept_variant#the same word pasted decomposed is refused as a duplicate`, `integration/concept_variant#a word stored decomposed before WORD-04 and saved again keeps its`, `integration/vocabulary_repository#saves its words in the composed Unicode form`, `flows/word_change_flow#words typed with Hangul, accents and apostrophes` (part: the text typed on screen is kept), `flows/word_change_flow#a word pasted in decomposed form is saved composed` (part: the word pasted on screen, then accepted in the quiz) |
| WORD-05 | A word → Edit and save → the new form is shown | H | ✅ | `widget/screens/list_detail_screen#editing a word updates the tile` |
| WORD-06 | Word edited → next session → the card shows the new form | H | ✅ | `flows/word_change_flow#a rewritten word shows its new form in the next session` |
| WORD-07 | Word edited → answer with the old form → refused | H | ✅ | `flows/word_change_flow#its old form is no longer accepted` |
| WORD-08 | Word edited → its progress follows the written rule (the progress of the old form is removed) | H | ✅ (Thomas's rule, [ADR of 4 December](../decisions/2026-12-04-word-forms-edits-and-due-day.md): an edited word counts as deleted then added and starts from zero; since V1-08 on 19 December, a new text on either side removes the progress of the whole pair (every variant of the word), both ways, and keeps the review history, as a deletion does; saving the same words or changing only the register or the language keeps it; a starter word rewritten offline does not inherit the server copy's progress) | `integration/concept_variant#rewriting one side removes the progress of the whole pair only`, `integration/seed_starter_lists#a starter word rewritten offline does not inherit the server progress`, `flows/word_change_flow#a rewritten word starts again from zero` (part: the edit made on screen) |
| WORD-09 | A word → Delete then Cancel → it stays | M | ✅ | `widget/screens/list_detail_screen#deleting a word then cancelling keeps the word` |
| WORD-10 | A word → Delete and confirm → it disappears from the list | H | ✅ | `widget/screens/list_detail_screen#deleting a word removes its tile` |
| WORD-11 | Word deleted → next session → it no longer appears | H | ✅ | `flows/word_change_flow#a deleted word leaves the next session` (part: the next session, after a deletion made on screen), `integration/smart_lists#repository concept deletion removes due and in-progress cards` |
| WORD-12 | Word deleted → home screen → it is no longer counted in the due cards | H | ✅ | `flows/word_change_flow#and the home count of cards to review` (part: the home screen counter, after a deletion made on screen), `integration/smart_lists#repository concept deletion removes due and in-progress cards` |
| WORD-13 | A word with variants → session → each variant is accepted | H | ✅ | `integration/quiz_load_cards#each synonym of a word is accepted` |
| WORD-14 | A word already present → add it → flagged or merged, no silent duplicate | M | ✅ (refused with a message on add, case and spaces ignored; a suggestion already present is skipped without stopping the batch, and the sheet marks it `list_detail.ai_added` ("Added"); editing a word does not check; since V1-09, decomposed text is recognised, see WORD-04) | `integration/vocabulary_repository#is refused as a duplicate, even with other case` (part: the repository ignores case and spaces of both words, which the screen does not trim for suggestions)<br>`integration/vocabulary_repository#with another translation is a new word` (part: the database keeps a word with another translation)<br>`widget/screens/list_detail_screen#adding a word already in the list says so`<br>`widget/screens/list_detail_screen#a suggestion already in the list is skipped` |
| WORD-15 | The list changes while editing → save → `list_detail.word_pair_changed` ("The list has changed. Close this form and open it again.") | L | ✅ | `widget/screens/list_detail_screen#a changed pair rejects an already open` |
| WORD-16 | Empty list → open → `list_detail.empty_title` ("No words yet") and a button | L | ✅ | `widget/screens/list_detail_screen#empty preview asks for words` |

## 7. Import and export

| ID | Given → when → then | R | Status | Proof |
|---|---|---|---|---|
| IO-01 | A file exported by the app → Import → the list appears | H | ✅ | `flows/export_import_flow#imports back with the same pair and words`<br>`flows/import_list_flow#an exported list file is imported` |
| IO-02 | Successful import → show → the list name then `lists.import_snackbar_success` ("imported — {wordCount} words added") | M | ✅ | `flows/import_list_flow#an exported list file is imported` |
| IO-03 | Successful import → open the list → the words and their pairs are there | H | ✅ | `integration/vocabulary_repository#opens as a list with its words and their pairs` (part: the real import writes the list, its words and its pairs to the database)<br>`widget/screens/list_detail_screen#renders the list name and its word tiles` |
| IO-04 | A list → Export (list or menu) → a file is offered for sharing | H | ✅ | `flows/export_import_flow#a list exported from its page reaches the share sheet` (part: the real file reaches the share sheet)<br>`widget/screens/lists_screen#anchors to the list menu` |
| IO-05 | Export then reimport → same language pair | H | ✅ | `flows/export_import_flow#imports back with the same pair and words` (part: the pair kept by the real file exported then reimported through the screens)<br>`integration/vocabulary_repository#round-trip preserves the list language pair` |
| IO-06 | Export then reimport → same words and variants | H | ✅ | `flows/export_import_flow#imports back with the same pair and words` (part: the same words, concept by concept; lower down, only the numbers of concepts and variants are compared)<br>`integration/vocabulary_repository#round-trip: export then re-import preserves concepts and variants` |
| IO-07 | Export then reimport → same tags, notes, examples | M | ✅ | `integration/vocabulary_repository#round-trip preserves a variant’s context tags and example` |
| IO-08 | Damaged file → Import → translated message, nothing created | H | ✅ ("empty or damaged" message, V1-10, 19 December) | `flows/import_list_flow#damaged one is refused` |
| IO-09 | Empty file → Import → translated message, nothing created | H | ✅ ("empty or damaged" message, V1-10, 19 December) | `flows/export_import_flow#an empty file and another app` |
| IO-10 | File from another app → Import → translated message, nothing created | H | ✅ ("not a PonderIn list export" message, V1-10, 19 December; a file needs a version and a `list` object with a name and concepts, so another app's file with a `list` object is refused too; a nested field of the wrong type is refused the same way: `integration/vocabulary_repository#a nested field of the wrong type`, `widget/screens/lists_screen#a file the repository refuses as not an export`) | `flows/export_import_flow#an empty file and another app` |
| IO-11 | Very large file → Import → technical limit respected, message | M | ✅ | `widget/screens/lists_screen#a file over 5 MB is refused` |
| IO-12 | Failure while writing → Import → no half-created list (V1-10) | H | ✅ (proved at the repository level, which the Import button calls; the lists already there stay intact; since 19 December the screen shows the translated "couldn't be saved" message, `widget/screens/lists_screen#a failed save shows a translated message`) | `integration/vocabulary_repository#a write failing midway leaves no half-created list` |
| IO-13 | Picker cancelled → Import → nothing happens, no error message | M | ✅ | `widget/screens/lists_screen#a cancelled picker does nothing` |
| IO-14 | Picker already open or no app available → Import → translated message (V1-10) | M | ✅ | `widget/screens/lists_screen#a picker that cannot open shows a translated` |
| IO-15 | The same file twice → Import → two lists, separate progress | M | ✅ | `integration/vocabulary_repository#two imports of the same JSON create two separate lists` |
| IO-16 | File of another pair → Import → list of that pair, visible in that direction | M | ✅ | `integration/vocabulary_repository#from another language pair keeps that pair` |

## 8. Preparing a session

| ID | Given → when → then | R | Status | Proof |
|---|---|---|---|---|
| SET-01 | Choose a list → start → the cards come from that list | H | ✅ | `integration/quiz_load_cards#a list session only loads cards from the chosen list` (part: the filter of the real query)<br>`widget/screens/start_session_screen#full journey` |
| SET-02 | `start_session.smart_due` ("Due now") → start → only the due cards, all lists | H | ✅ | `widget/screens/start_session_screen#smart list: picking`<br>`integration/quiz_load_cards#a due-only session loads the due cards of every list` (part: the real query: the due cards of every list) |
| SET-03 | `start_session.smart_in_progress` ("In progress") → start → only the words already started | M | ✅ | `widget/screens/start_session_screen#starts an in-progress session` |
| SET-04 | List direction → start → the cards show the source language | H | ✅ | `integration/quiz_load_cards#the list direction asks in French and expects Korean` (part: the real query returns the list direction)<br>`widget/screens/quiz_screen#flashcard: flip reveals the answer`<br>`widget/screens/start_session_screen#each direction starts the session in that direction` |
| SET-05 | Reverse direction → start → the cards show the target language | H | ✅ | `integration/quiz_load_cards#the reverse direction asks in Korean and expects French` (part: the real query returns the reverse direction)<br>`widget/screens/quiz_screen#a finished session is recorded with its mode and direction`<br>`widget/screens/start_session_screen#each direction starts the session in that direction` |
| SET-06 | Both directions → start → the two directions alternate | M | ✅ | `integration/quiz_load_cards#both directions: cards mix` |
| SET-07 | N cards chosen → start → the session has at most N cards | M | ✅ | `integration/progress_repository#respects the limit parameter` (part: the limit applied by the real query)<br>`widget/screens/start_session_screen#the CTA label shows the selected card count` |
| SET-08 | Each mode → start → the session is in that mode | H | ✅ | `widget/screens/start_session_screen#each quiz type starts the session in that mode`<br>`widget/screens/quiz_screen#flashcard: Je savais is stored as good`<br>`widget/screens/quiz_screen#typing: a right answer shows Correct and is stored as good`<br>`widget/screens/quiz_screen#Voir la réponse shows the answer and stores a miss`<br>`widget/screens/quiz_screen#a right spoken answer shows JUSTE and is not read back` |
| SET-09 | Source without cards → start → `quiz.no_cards_available` ("No cards are available for this selection."), no session | M | ✅ | `integration/quiz_load_cards#no due cards exposes a retryable empty state` |
| SET-10 | No list → open → `start_session.empty_lists` ("Create a list first") | L | ✅ | `widget/screens/start_session_screen#empty lists: no language to pick` |
| SET-11 | Lists studied and not studied → open → two groups | L | ✅ | `widget/screens/start_session_screen#lists split into` |

## 9. Session: common to all modes

| ID | Given → when → then | R | Status | Proof |
|---|---|---|---|---|
| QUIZ-01 | A card → grade it → its FSRS schedule is saved | H | ✅ | `widget/screens/quiz_screen#flashcard: flip reveals the answer`<br>`integration/progress_repository#three Good ratings keep the learned interval on SQLite readback` (part: the schedule read back from the SQLite database) |
| QUIZ-02 | A graded card → double tap → a single grade saved | H | ✅ | `flows/double_tap_flow#a grade tapped twice on a flashcard records one grade only` (part: the double tap made on the card screen)<br>`flows/double_tap_flow#tapped twice in a typed session` (part: the double tap made on the Write screen)<br>`integration/quiz_session_history#a flashcard graded twice records one review event` |
| QUIZ-03 | Graded card → show → `quiz.next_review_in_days` ("Next review in {days} days") or `quiz.next_review_tomorrow` ("Next review tomorrow") matches the saved date | M | ✅ | `widget/screens/quiz_screen#vocabulary verdict shows the interval returned by the saved rating` |
| QUIZ-04 | A card passed without an answer → end of the cards → it comes back as a catch-up | H | ✅ (card passed without an answer with `quiz.hf_skip` ("Skip"); a wrong answer is graded and does not come back in the session) | `widget/screens/quiz_screen#a card passed without an answer comes back after the last` |
| QUIZ-05 | Catch-up → show → `quiz.review_tail` ("Review {n}/{m}") right | L | ✅ | `widget/screens/quiz_screen#hands-free deferred cards show their actual retry position`<br>`widget/screens/quiz_screen#a card passed without an answer comes back after the last` |
| QUIZ-06 | Both directions → session → never the same card twice in the same direction | M | ✅ | `unit/quiz/session_assembly#adjacent same-concept pair` |
| QUIZ-07 | Session in progress → Quit → the cards already graded stay graded | H | ✅ | `flows/killed_app_flow#in the middle of a session keeps the cards already graded` |
| QUIZ-08 | Session in progress → Quit → no finished session in the history | M | ✅ | `widget/screens/quiz_screen#Quitter in the middle of a session records no finished` |
| QUIZ-09 | End of session → summary → right percentage | H | ✅ | `widget/screens/quiz_screen#the summary score counts the cards shown` |
| QUIZ-10 | End of session → summary → `quiz.summary_correct_count` ("{correct} / {total} correct") right | H | ✅ | `widget/screens/quiz_screen#the summary score counts the cards shown`<br>`golden/session_golden#a card session runs to its summary` (revalidation: the summary's score, captured) |
| QUIZ-11 | Summary → Recommencer (restart) → new session on the same selection | M | ✅ | `widget/screens/quiz_screen#summary actions can restart` |
| QUIZ-12 | Summary → Accueil (home) → back to the home screen | M | ✅ | `widget/screens/quiz_screen#done goes home` |
| QUIZ-13 | End of session → history → a row with list, mode, direction, score | H | ✅ | `widget/screens/quiz_screen#a finished session is recorded with its mode and direction`<br>`widget/screens/profile_stats_screen#a history row shows the list, the mode, the direction`<br>`flows/quiz_history_flow#a session with mistakes shows its score` (part: the session finished on screen appears with its list and its score on the Progress screen) |
| QUIZ-14 | First session of the day → end → the day counts for the streak | H | ✅ (streak computed on the device, offline too, [ADR of 4 December](../decisions/2026-12-04-offline-streak.md)) | `flows/streak_flow#a first session starts a 1-day streak`<br>`flows/streak_flow#four days studied up to yesterday grow to five` |
| QUIZ-15 | Day studied → end → the evening streak reminder is cancelled | M | ✅ | `widget/screens/quiz_screen#offline quiz completion keeps the streak warning off` |
| QUIZ-16 | Loading the cards fails → open → translated message and a way back | M | ✅ | `widget/screens/quiz_screen#a failed card read is localized` |
| QUIZ-17 | Landscape, keyboard open, very large text → answer → buttons reachable | M | ✅ | `widget/screens/quiz_screen#landscape typing keeps input` |
| QUIZ-18 | Android back button in a session → press → confirmation or exit without loss | H | ✅ (the back button leaves the session without confirmation; the grades given stay) | `widget/screens/quiz_screen#the Android back button in a session leaves without losing`<br>`widget/screens/quiz_screen#system back handles PCM cleanup failure` |

## 10. Cards mode

| ID | Given → when → then | R | Status | Proof |
|---|---|---|---|---|
| CARD-01 | Card face down → tap → the answer is shown | M | ✅ | `widget/screens/quiz_screen#flashcard: flip reveals the answer` |
| CARD-02 | Card face down → try to grade oneself → impossible | M | ✅ | `widget/screens/quiz_screen#flashcard: a hidden card cannot be graded` |
| CARD-03 | Card flipped → `v3.card_knew` ("I knew it") → grade "good" saved | H | ✅ | `widget/screens/quiz_screen#flashcard: Je savais is stored as good, not easy`<br>`widget/screens/quiz_screen#flashcard grades are available as focusable buttons` |
| CARD-04 | Card flipped → `v3.card_again` ("Not yet") → grade "again" saved | H | ✅ | `integration/progress_repository#new card + Again` (part: the "again" grade read back from the database)<br>`integration/progress_repository#a padded card rated again then good` (part: the next grade starts from the saved "again" review)<br>`widget/screens/quiz_screen#flashcard grades are available as focusable buttons` |
| CARD-05 | Grade given → scheduling → date as FSRS says | H | ✅ (date read back from the database for each grade, through the use case the cards call) | `integration/progress_repository# grade stores the date FSRS schedules` (part: the date read back from the database)<br>`unit/quiz/fsrs_algorithm#again → learning, 1-day interval`<br>`unit/quiz/fsrs_algorithm#good → still learning at 1 day`<br>`unit/quiz/fsrs_algorithm#easy → graduates straight to review` |
| CARD-06 | Grade given → show → the next card | M | ✅ | `widget/screens/quiz_screen#flashcard grades are available as focusable buttons` |
| CARD-07 | Card flipped → swipe right → same as `v3.card_knew` ("I knew it") | M | ✅ | `widget/screens/quiz_screen#flashcard: flip reveals the answer` |
| CARD-08 | Card flipped → swipe left → same as `v3.card_again` ("Not yet") | M | ✅ | `widget/screens/quiz_screen#flashcard: swiping left is stored as again` |
| CARD-09 | Card → `quiz.play_audio` ("Play audio") → the word is read in its language | M | ✅ (button added on 6 December, Thomas's decision: it reads the visible side, the question then the answer) | `widget/screens/quiz_screen#flashcard: Écouter reads the visible word in its language` |
| CARD-10 | Last card → grade it → the summary is shown | M | ✅ | `widget/screens/quiz_screen#flashcard: flip reveals the answer` |

## 11. Write mode

| ID | Given → when → then | R | Status | Proof |
|---|---|---|---|---|
| TYPE-01 | Exact answer → `quiz.validate` ("Check") → `quiz.typing_correct` ("Correct!"), grade "good" | H | ✅ (`quiz.typing_correct` since 6 December, Thomas's decision) | `widget/screens/quiz_screen#typing: a right answer shows Correct and is stored as good`<br>`widget/screens/quiz_screen#typing: a correct answer shows the correct verdict` |
| TYPE-02 | Wrong answer → `quiz.validate` ("Check") → `quiz.typing_wrong` ("Review it! Answer:") with the right one, grade "again" | H | ✅ (`quiz.typing_wrong` ("Review it! Answer:") then the right answer since 6 December, Thomas's decision) | `widget/screens/quiz_screen#typing: a wrong answer shows the right one and is stored`<br>`widget/screens/quiz_screen#typing: a wrong answer shows the wrong verdict` |
| TYPE-03 | Answer without accents → `quiz.validate` ("Check") → accepted according to the rule | H | ✅ (the rule at Unit level; the Widget test proves that the Write screen applies it) | `unit/core/answer_validator#documented normalisations still pass`<br>`widget/screens/quiz_screen#typing: an answer without accents is accepted` (part: the Write screen applies the rule) |
| TYPE-04 | Capitals or extra spaces → `quiz.validate` ("Check") → accepted | H | ✅ (the rule at Unit level; the Widget test proves that the Write screen applies it) | `unit/core/answer_validator#documented normalisations still pass`<br>`widget/screens/quiz_screen#typing: capitals and extra spaces are accepted` (part: the Write screen applies the rule) |
| TYPE-05 | A typo, an article or a "to" added or missing, an apostrophe or a hyphen forgotten → `quiz.validate` ("Check") → refused (V1-09: dictionary form, no similarity; Thomas's rule of 7 December) | H | ✅ (the rule at Unit level; the Widget test proves that the Write screen applies it) | `unit/core/answer_validator#no similarity: a typo is wrong`<br>`unit/core/answer_validator#the dictionary form only: nothing added, nothing left out`<br>`unit/core/answer_validator#apostrophes, hyphens and spaces must be typed as written`<br>`widget/screens/quiz_screen#typing: a one-letter typo is refused` (part: the Write screen applies the rule) |
| TYPE-06 | Another similar word, a negation or a suffix → `quiz.validate` ("Check") → refused | H | ✅ (the rule at Unit level; the Widget test proves that the Write screen applies it) | `unit/core/answer_validator#negation, affixes, particles and extra words change the meaning`<br>`widget/screens/quiz_screen#typing: a negation of the answer is refused` (part: the Write screen applies the rule) |
| TYPE-07 | Hangul typed syllable by syllable → `quiz.validate` ("Check") → compared correctly | H | ✅ (the rule at Unit level; the Widget test proves that the Write screen applies it) | `unit/core/answer_validator#documented normalisations still pass`<br>`unit/core/answer_validator#canonical French and Hangul equivalents`<br>`widget/screens/quiz_screen#typing: Hangul typed as separate letters is compared as` (part: the Write screen applies the rule) |
| TYPE-08 | Korean particle added or missing → `quiz.validate` ("Check") → refused in writing (V1-09), tolerated by voice | H | ✅ (the rules at Unit level; the Widget tests prove the refusal in writing and the acceptance by voice) | `unit/core/answer_validator#negation, affixes, particles and extra words change the meaning`<br>`unit/core/answer_validator#a heard run longer than the answer is cut back: answer + particle`<br>`widget/screens/quiz_screen#typing: an extra Korean particle is refused` (part: the Write screen refuses the particle)<br>`widget/screens/quiz_screen#saying the answer with a Korean particle is accepted` (part: voice tolerates the particle on screen) |
| TYPE-09 | A variant of the word or a declared variant (`accept`) → `quiz.validate` ("Check") → accepted | H | ✅ | `unit/core/answer_validator#declared forms of the accepted answer pass`<br>`unit/seed/declared_answers#a seed word lends its declared answers to quiz cards`<br>`widget/screens/quiz_screen#typing: a declared variant of a starter word is accepted` (part: the Write screen accepts the declared variant)<br>`widget/screens/quiz_screen#typing: a declared variant is stored as a right answer` (part: the answer is saved as right) |
| TYPE-10 | Empty field → `quiz.validate` ("Check") → nothing happens | L | ✅ (fixed on 6 December: an empty field submitted a wrong answer, in writing as with the voice mode keyboard) | `unit/answer_validator#blank string is always incorrect`<br>`widget/screens/quiz_screen#typing: an empty answer does nothing` (part: the Write screen ignores the empty field)<br>`widget/screens/quiz_screen#the voice keyboard ignores an empty answer` (part: the voice keyboard ignores the empty field) |
| TYPE-11 | Physical keyboard → Enter → submits | L | ✅ | `widget/screens/quiz_screen#typing submits and continues to the next card by keyboard` |
| TYPE-12 | The phone's Korean keyboard → type → correct input | M | 📵 (V1-20 physical acceptance test) |  |

## 12. Voice mode

| ID | Given → when → then | R | Status | Proof |
|---|---|---|---|---|
| VOICE-01 | Microphone allowed → `quiz.voice_start_microphone` ("Start microphone") → `quiz.stt_listening` ("Listening · {lang}") | H | ✅ (fixed on 6 December on Thomas's decision: in voice mode, `quiz.stt_listening` ("Listening · {lang}") is shown while listening) | `widget/screens/quiz_screen#Activer le microphone opens a visible listening state`<br>`widget/screens/quiz_screen#voice microphone has a localized name` |
| VOICE-02 | Right answer said → end of listening → `quiz.feedback_correct` ("CORRECT!"), grade "good" | H | ✅ | `unit/quiz_orchestration/voice_turn_machine#transition → prompt → cue → mic → match → grade correct`<br>`widget/screens/quiz_screen#shows its verdict screen with the answer` (part: `quiz.feedback_correct` shown on screen) |
| VOICE-03 | Wrong answer said → end of listening → `quiz.feedback_wrong` ("TO REVIEW"), right answer shown | H | ✅ | `unit/quiz_orchestration/voice_turn_machine#a real wrong answer grades wrong`<br>`widget/screens/quiz_screen#shows its verdict screen with the answer` (part: `quiz.feedback_wrong` and the right answer on screen) |
| VOICE-04 | Nothing said → end of listening → `quiz.stt_not_recognised` ("Not recognised — tap again to retry"), retry possible | M | ✅ | `unit/quiz_orchestration/voice_turn_machine#silence retries with the prompt`<br>`widget/screens/quiz_screen#system voice distinguishes terminal` (part: `quiz.stt_not_recognised` and the new attempt on screen) |
| VOICE-05 | Microphone refused → turn on → translated message and keyboard fallback | H | ✅ (fixed on 6 December: `quiz.stt_unavailable` ("Microphone unavailable — check permissions in settings.") then the keyboard field, with the System engine as with Course; in hands-free, the message is shown on the card, without grading or skipping the card) | `widget/screens/quiz_screen#a refused microphone under Système says so` (part: the message on screen, System voice)<br>`widget/screens/quiz_screen#a refused microphone under Course says so` (part: the refusal seen by the shared recorder of the Course engine, the default one, leads to the message and the keyboard)<br>`widget/screens/quiz_screen#hands-free with a refused microphone says so and grades` (part: the translated message in hands-free, with no grade given)<br>`unit/speech/system_stt_engine#a failed start says whether the microphone was refused`<br>`unit/speech/speech_recognition_service#an unknown microphone permission does not blame the microphone`<br>`widget/screens/quiz_screen#a rejected native recorder permission allows a safe retry` (part: the safe new attempt on screen) |
| VOICE-06 | No engine → turn on → `quiz.stt_no_engine` ("No speech recognizer available") | H | ✅ (fixed on 6 December: the message is shown when the microphone is tapped, then the keyboard field) | `widget/screens/quiz_screen#no ready recognizer says so and offers the keyboard`<br>`widget/widgets/stt_status_strip#a finished attempt without any engine says so` |
| VOICE-07 | Microphone busy → turn on → message and retry | M | ✅ | `widget/screens/quiz_screen#waits for system release` |
| VOICE-08 | Listening → Escape or exit → microphone closed, late result ignored | M | ✅ | `widget/screens/quiz_screen#closes PCM and drops a delayed result` |
| VOICE-09 | Lenient tolerance → approximate answer → accepted | M | ✅ | `unit/core/answer_validator#drivingThreshold is tunable`<br>`widget/screens/settings_screen#stores the voice threshold` (part: the setting chosen on screen is saved)<br>`widget/screens/quiz_screen#near-miss spoken answer under` (part: the tolerance applied during the session) |
| VOICE-10 | Strict tolerance → the same answer → refused | M | ✅ | `unit/core/answer_validator#drivingThreshold is tunable`<br>`widget/screens/settings_screen#stores the voice threshold` (part: the setting chosen on screen is saved)<br>`widget/screens/quiz_screen#near-miss spoken answer under` (part: the tolerance applied during the session) |
| VOICE-11 | `quiz.voice_reveal` ("Show answer") → tap → answer shown, card graded "again" | M | ✅ | `widget/screens/quiz_screen#Voir la réponse shows the answer and stores a miss` |
| VOICE-12 | `quiz.voice_keyboard` ("Keyboard") → tap → switch to typing | M | ✅ | `widget/screens/quiz_screen#Clavier switches the card to a typed answer` |
| VOICE-13 | Whisper missing → choose the engine → consent asked before download | H | ✅ (V1-23: under Course, the default setting, a dialog shows the 142 MB size before the session starts, in voice and hands-free alike; System, an installed model or a saved answer asks nothing; the settings can change the answer on Android; the pinned address, size and SHA-256 are checked against the real file every night by `speech-model.yml`; the installation on a phone remains to be seen in V1-20) | `widget/screens/quiz_screen#voice Course asks before downloading the Whisper model`, `widget/screens/quiz_screen#hands-free Course also asks before downloading the Whisper`, `widget/screens/quiz_screen#a saved Whisper answer is not asked again`, `widget/screens/settings_screen#the speech model row stores the Whisper download consent` |
| VOICE-14 | Consent refused → answer → nothing is downloaded, fallback to the phone's engine | H | ✅ (V1-23: a refusal or a closed dialog allows no download, only an installed model may load, and the phone's recognizer listens; the model store makes no request without consent, see its unit test verified_model_store_test) | `widget/screens/quiz_screen#a refused Whisper download fetches nothing and the phone`, `widget/screens/quiz_screen#a dismissed Whisper question downloads nothing` |
| VOICE-15 | Real microphone, real voice → answer → recognised | H | 📵 (V1-20 physical acceptance test) |  |
| VOICE-16 | Answer said approximately or with words around it → end of listening → accepted if a group of heard words is close enough to the answer | H | ✅ (Thomas's V1 rule of the evening of 7 December: a single similarity score, with no meaning rule; "pas beau" (not nice) passes for "beau" (nice), a known limit) | `unit/core/answer_validator#right answers, misheard or with words around, pass`<br>`unit/core/answer_validator#a different word is refused`<br>`unit/core/answer_validator#known limits of a score without meaning` |
| VOICE-17 | Download allowed → the model downloads → its percentage is shown, then "Speech model installed" (`speech_model.installed`) | M | ✅ (24 December: in a voice or hands-free quiz under Course, and in the settings on Android; an already installed model loads without a message in the quiz; the settings check the file again, checksum included, before they say "installed") | `widget/screens/quiz_screen#the speech model download shows its progress, its end or its` (part: the messages on the quiz screen)<br>`widget/screens/settings_screen#the speech model row shows the download, its end and its` (part: the messages in the settings)<br>`widget/screens/settings_screen#the speech model row says when the model is installed` (part: the model found on the device)<br>`unit/speech/whisper_native_capture#a download reports each percent once, then the installation` |
| VOICE-18 | Model download fails → next cards → the reason and `common.retry` ("Try again") are shown, with no new download | H | ✅ (24 December: until then a wrong pinned checksum made the app download 142 MB at each listening; a file refused by its checksum stays refused after a restart; a download that did not finish, or a model the phone could not store or load, is not tried again on its own before a restart of the app) | `widget/screens/quiz_screen#the speech model download shows its progress, its end or its` (part: the reasons and the button on the quiz screen)<br>`unit/speech/whisper_native_capture#a failure is told and not repeated until the user asks`<br>`unit/speech/verified_model_store#a refused file is not downloaded again without a request`<br>`unit/speech/verified_model_store#a download cut short is a network failure, not a refusal`<br>`widget/screens/settings_screen#the speech model row still tells a refused file later` (part: the refusal shown in the settings after a restart) |

## 13. Hands-free mode (key feature)

| ID | Given → when → then | R | Status | Proof |
|---|---|---|---|---|
| HF-01 | Hands-free session → start without touching the screen → it runs to the summary | H | ✅ (proved with the System engine; the race of the Course setting is proved card by card; the Course setting, the default one, asks the Whisper consent before the session starts while the model is missing and no answer is saved, since V1-23 (VOICE-13)) | `widget/screens/quiz_screen#a whole hands-free session runs to its summary without a`<br>`widget/screens/quiz_screen#hands-free vocabulary awaits native configuration and both prompts` |
| HF-02 | New card → display → the word is read in its language | H | ✅ | `widget/screens/quiz_screen#hands-free vocabulary awaits native configuration and both prompts`<br>`widget/screens/quiz_screen#each word read in its language` |
| HF-03 | Word read → end of reading → sound cue then listening | H | ✅ | `widget/screens/quiz_screen#hands-free vocabulary awaits native configuration and both prompts`<br>`widget/screens/quiz_screen#recognizer preflight precedes first and retry opening cues`<br>`widget/screens/quiz_screen#native opening cue requires completion across failures` |
| HF-04 | Right answer said → verdict → `quiz.feedback_correct` ("CORRECT!") shown, the answer is not read back | H | ✅ | `unit/quiz/audio_policy#hands-free speaks only when the answer was wrong`<br>`widget/screens/quiz_screen#a right spoken answer shows JUSTE and is not read back` (part: `quiz.feedback_correct` on screen, without reading back) |
| HF-05 | Right answer → verdict → grade "good" saved | H | ✅ | `widget/screens/quiz_screen#a hands-free verdict advances once after background and resume`<br>`widget/screens/quiz_screen#a right spoken answer shows JUSTE and is not read back` |
| HF-06 | Right answer → verdict → next card automatically | H | ✅ (the Data test proves the grammar session, which the Widget test does not cover) | `integration/grammar_session#a hands-free correct answer advances only after its audio window` (part: the automatic move on in a grammar session)<br>`widget/screens/quiz_screen#a whole hands-free session runs to its summary without a` |
| HF-07 | Wrong answer → verdict → right answer read aloud | H | ✅ | `unit/quiz/audio_policy#hands-free speaks only when the answer was wrong`<br>`widget/screens/quiz_screen#a wrong spoken answer reads the right one aloud and is` (part: the right answer read during a session) |
| HF-08 | Wrong answer → verdict → grade "again" saved | H | ✅ | `unit/quiz_orchestration/voice_turn_machine#a real wrong answer grades wrong`<br>`widget/screens/quiz_screen#a wrong spoken answer reads the right one aloud and is` (part: the grade saved by the screen) |
| HF-09 | Nothing heard → end of listening → new attempt, `quiz.hf_not_heard_retry` ("I didn't hear you clearly — try again ({attempt}/{total})") | H | ✅ | `unit/quiz_orchestration/voice_turn_machine#silence retries with the prompt`<br>`widget/screens/quiz_screen#silence retries with essai n/3, skips ungraded, then pauses` (part: `quiz.hf_not_heard_retry` with "n/3" on screen) |
| HF-10 | Last attempt without an answer → end → card skipped without a grade | H | ✅ | `unit/quiz_orchestration/voice_turn_machine#silence NEVER grades wrong`<br>`widget/screens/quiz_screen#silence retries with essai n/3, skips ungraded, then pauses` (part: the card skipped without a grade on screen) |
| HF-11 | Misunderstood → end → `quiz.hf_misheard` ("I didn't quite get that — say it again") | M | ✅ (fixed on 6 December, Thomas's rule: "not 100 % sure" is read from the analysis, since the engines give no usable confidence; a wrong answer close to the right one (score of 0.55 or more, the Lenient tolerance) makes the app say `quiz.hf_misheard` and gives another attempt; on the last attempt it is graded wrong; never in grammar, graded on the exact form) | `unit/quiz_orchestration/unsure_miss#a wrong answer close to the right one is not sure`<br>`unit/quiz_orchestration/unsure_miss#grammar is graded on the exact form, never close`<br>`unit/quiz_orchestration/voice_turn_machine#an unsure wrong answer asks again`<br>`widget/screens/quiz_screen#an unsure wrong answer says it was not understood and` (part: `quiz.hf_misheard` said and shown on screen) |
| HF-12 | Long silence → wait → pause `quiz.hf_paused_silence` ("I can't hear you") | M | ✅ | `unit/quiz_orchestration/voice_turn_machine#two silent-skipped cards in a row pause the session`<br>`widget/screens/quiz_screen#silence retries with essai n/3, skips ungraded, then pauses` (part: the pause on screen) |
| HF-13 | Listening → Pause → listening stopped, no relaunch | H | ✅ | `widget/screens/quiz_screen#hands-free pause cancels the scheduled retry`<br>`widget/screens/quiz_screen#Pause stops the open microphone and nothing relaunches it` |
| HF-14 | During the countdown → Pause → neither cue nor listening | H | ✅ | `widget/screens/quiz_screen#hands-free pause during countdown` |
| HF-15 | Paused → Reprendre (resume, or Enter) → the card resumes | H | ✅ | `widget/screens/quiz_screen#Enter resumes an automatic hands-free pause`<br>`widget/screens/quiz_screen#native opening cue requires completion across failures` |
| HF-16 | Card → `quiz.hf_repeat` ("Repeat") → the word is read again | M | ✅ | `widget/screens/quiz_screen#vocabulary prompt can be repeated after failure`<br>`widget/screens/quiz_screen#Répéter reads the word again before any failed attempt` |
| HF-17 | Card → Passer (skip) → card moved further on, without a grade | M | ✅ | `integration/grammar_session#each replay once without grading` (part: the deferral in a grammar session)<br>`widget/screens/quiz_screen#hands-free deferred cards show their actual retry position` |
| HF-18 | End of the cards → end cue → waits for the microphone to close | M | ✅ | `widget/screens/quiz_screen#the hands-free end cue waits for the capture to close` |
| HF-19 | Deferred cards → display → right retry position | L | ✅ | `widget/screens/quiz_screen#hands-free deferred cards show their actual retry position` |
| HF-20 | Grammar lesson in hands-free → card → instruction read | M | ✅ | `widget/screens/quiz_screen#hands-free awaits the grammar instruction and word on both cards` |
| HF-21 | Reading the instruction fails → card → message and `quiz.hf_repeat` ("Repeat") | M | ✅ | `widget/screens/quiz_screen#grammar TTS failure permits a retry` |
| HF-22 | End of session → history → the hands-free session is there | H | ✅ | `flows/hands_free_flow#a hands-free review chosen on the daily path runs to its` |
| HF-23 | Incoming call during the session → end of the call → clean pause then resume | H | ✅ (on Android, 23 December: a call often rings in a banner with the app still in front, and the session went on; it now stops as soon as the phone rings and reads the card again after the call; a phone set to silent may only pause it once the call is answered; the answers are simulated on the emulator, the real microphone is VOICE-15) | `widget/screens/quiz_screen#a hands-free verdict advances once after background and resume`<br>`widget/screens/quiz_screen#a ringing phone closes the microphone`<br>`patrol_test/offline/hands_free#a call pauses the hands-free session until it ends` (part: a call that rings, is answered and ends on a real Android system) |
| HF-24 | Screen locked → session → continues or pauses cleanly | H | ✅ (it pauses, and resumes once unlocked; the answers are simulated, the real microphone is VOICE-15) | `patrol_test/offline/hands_free#a locked screen pauses the hands-free session until it is` |
| HF-25 | Bluetooth headset or car → session → sound and microphone through the headset | M | 📵 (V1-20 physical acceptance test) |  |

## 14. Spaced review over time

| ID | Given → when → then | R | Status | Proof |
|---|---|---|---|---|
| SRS-01 | Card graded "good" today → before the day of its date (today) → it is not due | H | ✅ | `flows/spaced_review_flow#a card known today is not due before its date` (part: a "good" grade today sets the date to the next day, seen from the home screen)<br>`integration/progress_repository#excludes future-scheduled cards` |
| SRS-02 | Same card → on the day of its date → it is due | H | ✅ (due from the start of its day, rule of the [ADR of 4 December](../decisions/2026-12-04-word-forms-edits-and-due-day.md), fixed on Thomas's decision of 6 December) | `integration/progress_repository#a card is due from the start of its review day`<br>`integration/smart_lists#the daily counter counts a card due later today`<br>`integration/progress_repository#a list session loads a card due later today before a new card`<br>`integration/progress_repository#a list session offers a card dated tomorrow only as an early`<br>`integration/smart_lists#the due counters and loads never ask SQLite for the local time` |
| SRS-03 | Same card → on the day of its date → the home screen counts it in `v3.words_due` ("{count} cards to review") | H | ✅ | `flows/spaced_review_flow#comes back on the home screen and in the review on its date` (part: the card comes back on the home screen on the day of its date)<br>`integration/smart_lists#the daily counter counts a card due later today` |
| SRS-04 | Same card → on the day of its date → the daily review (`v3.choose_mode`, "Choose a mode") offers it | H | ✅ | `flows/spaced_review_flow#comes back on the home screen and in the review on its date` |
| SRS-05 | Card graded "again" → shortly after → it is due again | H | ✅ | `integration/progress_repository#an Again grade comes back due a short time later` |
| SRS-06 | Successive "good" intervals → several reviews → the intervals grow | H | ✅ | `integration/progress_repository#Good grades given on each date make the intervals grow` |
| SRS-07 | A lapse after several "good" → grade "again" → the interval restarts short | H | ✅ | `integration/progress_repository#an Again grade after several Good ones restarts with a short` |
| SRS-08 | 30 days away → reopen → all overdue cards are due, without error | H | ✅ | `flows/spaced_review_flow#after 30 days away every card is due` |
| SRS-09 | More due cards than the session size → review → session capped, the rest waits | M | ✅ | `integration/quiz_load_cards#both directions fill a due-only limit` |
| SRS-10 | Daylight saving change (summer / winter) → the next day → the scheduled cards are due | M | ✅ (V1-26: an interval of n days lands on the n-th calendar day at the same local time, or one hour later when that time is in the hour skipped by summer time; a card graded at 23:30 the evening before summer time or at 00:30 on winter time day is due the next day, not a day late or the same day; the same holds for learning, review and relearning cards graded again or good, and the helper puts 7 and 30 days on the 7th and 30th day; checked in Europe/Paris) | `unit/quiz/clock_change#graded late the evening before summer time`<br>`unit/quiz/clock_change#graded just after midnight on winter time day`<br>`unit/quiz/clock_change#around the clock changes, a card graded at midday`<br>`unit/quiz/clock_change#an interval of n days across a clock change`<br>`unit/quiz/clock_change#every card state and grade across a clock change` |
| SRS-11 | Time zone change → reopen → no lost card and no absurd date | M | ✅ (Paris, Tokyo and New York; no defect found: review dates are instants, and away from clock changes a card known once is due on the next local day of the zone the phone is in; landing on the day before, the streak counts up to the local day, rule of the [ADR of 4 December](../decisions/2026-12-04-offline-streak.md)) | `unit/core/fsrs_time_zone#a card graded in one time zone is due on the next local day`<br>`unit/core/fsrs_time_zone#a card graded again after the trip counts the days`<br>`flows/time_zone_flow#from Paris to Tokyo then New York, every card comes back` (part: the app reopened in each zone on the same database, its cards, their dates and the home screen)<br>`flows/time_zone_flow#landing on the day before, the streak counts up to` (part: the streak shown when the local day is behind the last study day) |
| SRS-12 | Phone clock set back → reopen → no negative scheduling | M | ✅ | `flows/spaced_review_flow#with the phone clock set two days back` |
| SRS-13 | Word in review for 21 days → calculation → mastered | M | ✅ | `unit/quiz/fsrs_algorithm#review + >= 21 scheduled days → mastered` |

## 15. Streak

| ID | Given → when → then | R | Status | Proof |
|---|---|---|---|---|
| STRK-01 | No streak → study → streak of 1 | H | ✅ (on the device, from the local study days of the local profile; V1 has no server chain, [local identity](../plans/2026-12-18-local-identity.md)) | `flows/streak_flow#a first session starts a 1-day streak` (part: the session saves the day and the home screen shows it)<br>`unit/social/streak#no study anywhere shows 0, a first local day shows 1` |
| STRK-02 | Streak of N studied yesterday → study today → N+1 | H | ✅ (on the device, from the local study days; V1 has no server chain) | `flows/streak_flow#four days studied up to yesterday grow to five` (part: the session saves the day and the home screen shows it)<br>`unit/social/streak#a local day today extends the chain the server confirmed`<br>`unit/providers/displayed_streak_provider#a screen left open across midnight counts the new day` |
| STRK-03 | Streak of N → study twice the same day → still N | H | ✅ (on screen for N = 1; the day is saved only once) | `flows/streak_flow#a second session the same day keeps it at 1` |
| STRK-04 | Streak of N, a day missed → study → 1 | H | ✅ (after a missed day the displayed streak drops to 0, then 1 with the session, on the device) | `flows/streak_flow#after a missed day the streak is lost` (part: the session after a missed day, shown on the home screen)<br>`unit/social/streak#after a missed day, studying today restarts at 1` |
| STRK-05 | Session started before midnight, finished after → end → the right day counts | M | ✅ (the calendar day of the end of the session counts, as [synchronisation](../synchronization.md) says) | `widget/screens/quiz_screen#a session started before midnight and finished after counts` |
| STRK-06 | Streak of N → home, profile, statistics → N shown everywhere | M | ✅ | `widget/screens/profile_stats_screen#home, profile and statistics show the same streak` (part: the three screens show the same figure)<br>`unit/providers/displayed_streak_provider#a screen left open across midnight counts the new day` |
| STRK-07 | Best streak → shown on the profile → right | L | ✅ (the longest run of the local study days, kept after a break; not read from the account, which V1 does not have; a dash if the days cannot be read) | `integration/quiz_session_dao#the longest run of study days counts one owner` (part: the database count)<br>`widget/screens/profile_stats_screen#the profile best streak is the longest run of study days`<br>`widget/screens/profile_stats_screen#the profile best streak grows with the current streak`<br>`widget/screens/profile_stats_screen#an unreadable best streak shows a dash on the profile` |

## 16. Grammar lessons

| ID | Given → when → then | R | Status | Proof |
|---|---|---|---|---|
| GRAM-01 | Required vocabulary not known → open the lesson → locked | H | ✅ | `flows/grammar_lesson_flow#a locked lesson leads to its vocabulary` |
| GRAM-02 | Locked lesson → tap the required vocabulary → opens that list | M | ✅ | `flows/grammar_lesson_flow#a locked lesson leads to its vocabulary` |
| GRAM-03 | 80 % overall and 70 % per list known → open → unlocked | H | ✅ | `unit/grammar/grammar_provider#saved progress at 80% overall with both lists at 70% unlocks`<br>`widget/screens/grammar_screen#an unlocked rule shows mastery progress and opens its lesson` (part: the screen shows the unlocked lesson) |
| GRAM-04 | 79 % overall → open → still locked | H | ✅ | `unit/grammar/grammar_provider#saved progress at 79% overall keeps the lesson locked`<br>`integration/list_stats#weighted total prevents` (part: the total weighted by the number of words, on lists of different sizes)<br>`widget/screens/grammar_screen#a locked rule shows the unlock bar` (part: the screen shows the locked lesson) |
| GRAM-05 | One required list at 69 % → open → still locked | H | ✅ | `unit/grammar/grammar_provider#saved progress with one list at 69% keeps the lesson locked`<br>`widget/screens/grammar_screen#a locked rule shows the unlock bar` (part: the screen shows the locked lesson) |
| GRAM-06 | Unlocked lesson → `grammar.open_lesson` ("Read the lesson") → pages in order | M | ✅ | `widget/screens/grammar_lesson_screen#keeps reading and pagination` |
| GRAM-07 | Example page → `lesson.example_open` ("See details") → translation shown | L | ✅ | `widget/screens/grammar_lesson_screen#opens contextual example details` |
| GRAM-08 | Last page → Passer aux exercices (go to the exercises) → session preparation | M | ✅ | `widget/screens/grammar_lesson_screen#continues from the final lesson page to practice` |
| GRAM-09 | Particle exercise → right answer → accepted | H | ✅ | `unit/grammar/grammar_drill_generator#particle drills apply the rule correctly`<br>`integration/grammar_session#catalog nouns take the topic particle of their last sound` (part: the real words of the catalogue)<br>`integration/grammar_session#catalog nouns take the subject and object particles` (part: the real words of the catalogue)<br>`integration/grammar_session#a decomposed Korean catalog word still takes the batchim particle` (part: a real decomposed catalogue word) |
| GRAM-10 | Conjugation exercise → right answer → accepted | H | ✅ | `unit/grammar/grammar_drill_generator#conjugation drills use only verbs`<br>`integration/grammar_session#catalog verbs take the Korean polite present` (part: the real verbs of the catalogue)<br>`integration/grammar_session#KO to FR present cards grade the lesson forms from the catalog` (part: the real verbs of the catalogue, KO→FR direction)<br>`integration/grammar_session#English catalog drills admit authored forms of to be busy` (part: the real English catalogue)<br>`integration/grammar_session#Italian catalog present grades studi for studiare in p2sg` (part: the real Italian catalogue) |
| GRAM-11 | Negation exercise → right answer → accepted | H | ✅ | `integration/grammar_session#real Korean negation grades` |
| GRAM-12 | Each bundled rule → its vectors → all pass | H | ✅ | `unit/grammar/korean_grammar#EVERY authored test vector`<br>`unit/grammar/latin_grammar#every authored test vector passes through the module` |
| GRAM-13 | Written exercise passed → end → the rule's mastery rises | H | ✅ | `integration/grammar_session#a correct typed answer records rule progress` |
| GRAM-14 | Exercise in cards mode → end → mastery does not move | H | ✅ | `integration/grammar_session#cartes NEVER records grammar progress` |
| GRAM-15 | Mastery reached → list of lessons → `grammar.status_mastered` ("Mastered") | M | ✅ | `widget/screens/grammar_screen#a mastered rule keeps its reader` (part: `grammar.status_mastered` on screen)<br>`unit/grammar/grammar_provider#derives locked, unlocked and mastered` |
| GRAM-16 | For each V1 direction → Lessons → lessons, or `grammar.no_curriculum` ("The grammar curriculum for this language is coming soon. Meanwhile, your vocabulary lists work as usual!") | H | ✅ | `unit/grammar/grammar_provider#loads every shipped grammar curriculum`<br>`widget/screens/grammar_screen#hub lists the lessons of` (part: the Lessons screen for each direction) |
| GRAM-17 | Not enough mastered vocabulary → practise → message, no empty session | M | ✅ | `widget/screens/grammar_reader_eligibility#its drill explains the missing ` |
| GRAM-18 | Lesson not found → open → translated message | L | ✅ | `widget/screens/grammar_lesson_screen#shows the unavailable-lesson message` |

## 17. Hangul level 0

| ID | Given → when → then | R | Status | Proof |
|---|---|---|---|---|
| HAN-01 | Direction towards Korean → open → Level 0 is offered | H | ✅ (reclassified: Level 0 shipped with its content, lot 10b, PR 67; offered first in the Lessons tab when the learner learns Korean) | `widget/screens/grammar_screen#the Korean hub offers the optional Niveau 0 first`<br>`flows/interface_language_journeys_flow#from the first launch leaves no French interface` (revalidation: the entry opens the course in English and Korean)<br>`golden/lessons_golden#the lessons tab opens a grammar lesson` (revalidation: Level 0 first in the lessons tab, captured) |
| HAN-02 | Level 0 → exercise → no audio required | H | ✅ (reclassified: Level 0 shipped, PR 67) | `widget/screens/script_screens#a practice needs no audio: no sound service` |
| HAN-03 | Recognition exercise → right answer → accepted | H | ✅ (reclassified: Level 0 shipped, PR 67) | `widget/screens/script_screens#a practice answered right ends with a full score` |
| HAN-04 | Recognition exercise → wrong answer → refused, right one shown | H | ✅ (reclassified: Level 0 shipped, PR 67) | `widget/screens/script_screens#a wrong pick shows the answer and a word its meaning` |
| HAN-05 | Level 0 finished → progress → saved | M | ✅ (reclassified: Level 0 shipped, PR 67; the best score of each group is kept and shown on the course) | `widget/screens/script_screens#a practice answered right ends with a full score, kept` |

## 18. Progress and statistics

| ID | Given → when → then | R | Status | Proof |
|---|---|---|---|---|
| STAT-01 | N sessions → Statistics → `stats.chip_sessions` ("Sessions") equals N | M | ✅ | `integration/quiz_session_history#completed quiz survives` (part: the session read back after reopening the real database)<br>`integration/quiz_session_dao#the statistics totals cover every session` (part: the totals of the real query)<br>`widget/screens/profile_stats_screen#the summary counts every session and card` |
| STAT-02 | N cards studied → Statistics → `stats.chip_cards` ("Cards") equals N | M | ✅ | `integration/quiz_session_history#completed quiz survives` (part: the session read back after reopening the real database)<br>`integration/quiz_session_dao#the statistics totals cover every session` (part: the totals of the real query)<br>`widget/screens/profile_stats_screen#the summary counts every session and card` |
| STAT-03 | N words mastered → Statistics → `stats.chip_mastered` ("Mastered") equals N | M | ✅ (counted live in the word progress, so it follows a reset or a deleted list; the chart keeps the count recorded at each session, Thomas's decision of 6 December, so the two can differ) | `integration/progress_repository#a mastered word counts as one mastered word` (part: the database count)<br>`integration/quiz_session_history#completed quiz survives` (part: the session read back after reopening the real database)<br>`widget/screens/profile_stats_screen#the summary counts every session and card`<br>`widget/screens/profile_stats_screen#the mastered figure follows a reset list` |
| STAT-04 | Sessions in two directions → Statistics → right totals (V1-13) | M | ✅ | `integration/progress_repository#one word mastered in both directions counts once` (part: the database count, two directions)<br>`integration/quiz_session_history#completed quiz survives` (part: the session read back after reopening the real database)<br>`integration/quiz_session_dao#the statistics totals cover every session` (part: the totals of the real query)<br>`widget/screens/profile_stats_screen#the summary counts every session and card` |
| STAT-05 | A session → history → list, score, direction, number of cards | M | ✅ | `integration/quiz_session_history#completed quiz survives` (part: the session read back after reopening the real database)<br>`widget/screens/quiz_screen#a finished session is recorded with its mode and direction`<br>`widget/screens/profile_stats_screen#a history row shows the list, the mode, the direction`<br>`flows/quiz_history_flow#a session with mistakes shows its score` (part: the session finished on screen appears with its list and its score on the Progress screen) |
| STAT-06 | No session → history → `stats.sessions_empty` ("No sessions yet.\nStart a quiz!") | L | ✅ | `widget/screens/profile_stats_screen#an empty history says there is no session yet` |
| STAT-07 | Words mastered over time → chart → right points | L | ✅ (points from before 6 December keep their doubled count, Thomas's decision of 6 December) | `integration/quiz_session_history#completed quiz survives` (part: the session read back after reopening the real database)<br>`integration/quiz_session_dao#the mastered chart points are the recorded counts` (part: the points of the real query)<br>`widget/screens/profile_stats_screen#the mastered chart draws one point per session` |
| STAT-08 | Interface in English or Korean → dates and numbers → format of that language (V1-13) | M | ✅ | `unit/core/number_format#a count and a percentage in the `<br>`widget/screens/profile_stats_screen#the streak and dates follow the ` (part: the streak unit and the dates on the Progress screen and the profile)<br>`widget/screens/profile_stats_screen#numbers and percentages follow the ` (part: the Progress screen shows its totals, scores and chart dates in that language) |
| STAT-09 | Progress opened from the profile → Back → profile; from the tab → stays in the tab (V1-12) | L | ✅ | `widget/screens/profile_stats_screen#opened from the profile returns to the profile`<br>`widget/screens/profile_stats_screen#opened as a tab has no Back and stays` |
| STAT-10 | A list → Reset progress → its cards become new again | M | ✅ | `integration/list_stats#progress so its words are new again` |
| STAT-11 | List reset → other lists → progress intact | M | ✅ | `integration/list_stats#does not touch another list` |
| STAT-12 | N words mastered → profile → `profile.stat_mastered` ("Mastered words") equals N, the same figure as Statistics (V1-13) | M | ✅ (counted live in the word progress of the device, not read from the account, which V1 does not have; a dash if the count cannot be read) | `integration/progress_repository#a mastered word counts as one mastered word` (part: the database count)<br>`widget/screens/profile_stats_screen#the mastered figure follows a reset list`<br>`widget/screens/profile_stats_screen#an unreadable mastered count shows a dash on the profile` |

## 19. Reminders

| ID | Given → when → then | R | Status | Proof |
|---|---|---|---|---|
| REM-01 | First launch → open → daily reminder scheduled at 09:00 | M | ✅ | `flows/reminder_flow#the daily reminder can be moved` (part: the reminder armed at the real app startup)<br>`widget/screens/notification_settings_screen#renders with both toggles on by default and schedules 09:00` |
| REM-02 | Change the time → confirm → rescheduled at the new time | M | ✅ | `widget/screens/notification_settings_screen#picking a reminder time reschedules` |
| REM-03 | New time → relaunch → time kept | M | ✅ | `flows/reminder_flow#the daily reminder can be moved` |
| REM-04 | Turn the reminder off → tap → schedule cancelled | M | ✅ | `widget/screens/notification_settings_screen#turning the daily reminder off persists and cancels it` |
| REM-05 | Reminder off → relaunch → stays off | M | ✅ | `widget/screens/notification_settings_screen#turning the daily reminder off persists and cancels it`<br>`flows/reminder_flow#a reminder turned off stays off after a relaunch` (part: the relaunch does not re-arm the reminder turned off and the switch stays off) |
| REM-06 | Day not studied → 8 PM → streak warning scheduled | M | ✅ | `unit/notifications/authenticated_reminders_policy#a streak not studied today arms its warning`<br>`unit/notifications/notification_schedule#active streak before 8 PM`<br>`unit/notifications/notification_schedule#Android schedules both notices in` |
| REM-07 | Day studied → end of session → streak warning cancelled | M | ✅ | `widget/screens/quiz_screen#offline quiz completion keeps the streak warning off` |
| REM-08 | Streak empty or expired → schedule → no streak warning | M | ✅ | `unit/notifications/notification_schedule#no streak → skip`<br>`unit/notifications/authenticated_reminders_policy#no streak or an expired one arms no warning` |
| REM-09 | Permission granted → ask → `notifications.permission_granted` ("Notifications enabled!") | M | ✅ | `widget/screens/notification_settings_screen#the permission tile asks the OS and reports` |
| REM-10 | Permission refused → ask → `notifications.permission_denied` ("Permission denied — check system settings.") | M | ✅ | `widget/screens/notification_settings_screen#the permission tile asks the OS and reports` |
| REM-11 | Exact alarm refused → ask → no false "granted" (M12) | M | ✅ | `unit/notifications/notification_schedule#Android asks for notifications then exact alarms`<br>`widget/screens/notification_settings_screen#the permission tile asks the OS and reports` (part: a request that is not granted shows `notifications.permission_denied`, not the grant message) |
| REM-12 | Test notification → tap → scheduled in 1 minute, without touching the daily reminder (M11) | L | ✅ | `unit/notifications/notification_schedule#the test notification takes its own slot`<br>`unit/notifications/notification_schedule#testNotificationSlot`<br>`widget/screens/notification_settings_screen#the test tile leaves the daily reminder alone` (part: the tap leaves the daily reminder and its setting as they were, on or off, and the message says whether the test was scheduled) |
| REM-13 | Interface language changed → reminders → texts rescheduled in that language | M | ✅ | `flows/settings_flow#the dark theme and the English language apply` (part: the language changed on screen reschedules the reminder)<br>`unit/notifications/authenticated_reminders_policy#a streak not studied today arms its warning`<br>`unit/notifications/notification_schedule#Android schedules both notices in` |
| REM-14 | Phone restarted → reminders → still scheduled | M | ✅ (seen on the daily reminder; the streak warning is kept by the same plugin and boot receiver) | `patrol_test/offline/reminders#after a phone restart the daily reminder is still shown` |
| REM-15 | Reminder time → arrives → the notification is shown | M | ✅ | `patrol_test/offline/reminders#the daily reminder is shown at its time` |
| REM-16 | Notification → tap → the app opens | M | ✅ | `patrol_test/offline/reminders#a tap on it opens the app` |
| REM-17 | Exact alarm refused → schedule → the daily reminder and the streak warning are scheduled approximately, not dropped | M | ✅ | `unit/notifications/notification_schedule#a refused exact alarm schedules both reminders approximately` |
| REM-18 | Exact alarm refused, a reminder on → open Notifications → `notifications.approximate_label` ("Approximate reminders") says so | M | ✅ | `widget/screens/notification_settings_screen#approximate reminders notice` |
| REM-19 | Exact alarms allowed or refused in the system settings → back in the app → both reminders scheduled again, exact or approximate | M | ✅ | `unit/notifications/authenticated_reminders_policy#check: both reminders are armed again`<br>`widget/screens/notification_settings_screen#only if the answer changed` (part: the return to the app with another screen open re-arms the daily reminder, only if the answer changed) |

## 20. Settings

| ID | Given → when → then | R | Status | Proof |
|---|---|---|---|---|
| SETG-01 | Dark theme → choose → the whole app is dark | L | ✅ | `flows/settings_flow#the dark theme and the English language` (part: the whole app dark, not only Settings)<br>`widget/screens/settings_screen#tapping the dark theme pill`<br>`golden/lists_golden#a first launch shows the home screen` (revalidation: each captured screen in the dark theme, compared with its reference) |
| SETG-02 | System theme → choose → follows the phone | L | ✅ | `flows/settings_flow#the dark theme and the English language` |
| SETG-03 | English language → choose → the whole interface in English | H | ✅ (every V1 journey, from the first launch and its preparation: each tab, daily path, a list, its words and their edit and delete dialogs, the four modes to their summaries, statistics with sessions, reminder settings, a grammar lesson, Level 0, export and import with their message; displayed texts, tooltips and screen-reader labels; no French left on each screen, and some text of the chosen language on it (the tab bar alone can give it); texts written in the code are UI-02; the subscription screen is not V1) | `flows/interface_language_flow#English chosen in the settings leaves no French`<br>`flows/settings_flow#the dark theme and the English language`<br>`flows/interface_language_journeys_flow#from the first launch leaves no French interface` |
| SETG-04 | Korean language → choose → the whole interface in Korean | H | ✅ (every V1 journey, from the first launch and its preparation: each tab, daily path, a list, its words and their edit and delete dialogs, the four modes to their summaries, statistics with sessions, reminder settings, a grammar lesson, Level 0, export and import with their message; displayed texts, tooltips and screen-reader labels; no French left and no overflow on each screen, and some text of the chosen language on it (the tab bar alone can give it); texts written in the code are UI-02; the subscription screen is not V1. Grammar rule titles are content: the five of the Korean rules are still in English in Korean (`assets/seed/grammar/ko/rules.json`, to complete, Thomas's decision of 4 December)) | `flows/interface_language_flow#Korean chosen in the settings leaves no French`<br>`flows/interface_language_journeys_flow#from the first launch leaves no French interface` |
| SETG-05 | Language chosen → relaunch → language kept | H | ✅ | `flows/relaunch_flow#the theme, language, voice speed, reminder and direction` |
| SETG-06 | Slow speech rate → read a word → read more slowly | M | ✅ | `widget/screens/settings_screen#selecting the fast speech option persists rate 1.1` (part: the choice made on screen is saved)<br>`unit/audio/audio_provider#the player reading words uses the chosen speech rate`<br>`unit/audio/flutter_tts_service#mobile release keeps queued requests fenced`<br>`unit/audio/audio_player_service#premium playback uses a cached Storage clip at the chosen` |
| SETG-07 | Pitch → read a word → pitch applied | L | ✅ (V1 reads every word with the device voice, which receives the pitch; it plays no recording, whose pitch cannot be changed) | `unit/settings/settings_provider#setPitch updates + persists`<br>`unit/audio/audio_provider#the player reading words uses the chosen speech rate`<br>`unit/audio/audio_provider#V1 reads a word that has a recording`<br>`unit/audio/flutter_tts_service#mobile release keeps queued requests fenced`<br>`widget/screens/settings_screen#stores the voice pitch` (part: the choice made on screen is saved) |
| SETG-08 | Voice tolerance → answer → tolerance applied | M | ✅ | `widget/screens/settings_screen#stores the voice threshold` (part: the setting chosen on screen is saved)<br>`unit/core/answer_validator#drivingThreshold is tunable`<br>`widget/screens/quiz_screen#near-miss spoken answer under` (part: the tolerance applied during the session) |
| SETG-09 | Listening time of N s → listen → listening lasts N s | M | ✅ (4 s and 12 s: the microphone of a hands-free turn is still open half a second before the chosen time and closed half a second after it) | `unit/settings/settings_provider#values are clamped to 3–15 seconds`<br>`widget/screens/quiz_screen#keeps the microphone open` (part: the microphone of a session stays open that long) |
| SETG-10 | Voice engine → choose → that engine is used | M | ✅ | `widget/screens/settings_screen#choosing the System engine stores it`<br>`widget/screens/quiz_screen#near-miss spoken answer under`<br>`widget/screens/quiz_screen#System starts without consulting the connectivity`<br>`widget/screens/quiz_screen#a rejected connectivity channel lets Course continue` |
| SETG-11 | V1 → open the settings → no account, subscription or sign-out section (V1-06) | H | ✅ (V1-06: the settings keep appearance, audio, notifications and language; `settings.section_account`, `settings.section_subscription` and `settings.signout` come back only with accounts, `settings.upgrade_button` only with accounts and subscriptions, V3) | `widget/screens/settings_screen#V1 has no account, subscription or sign-out section`<br>`flows/v1_scope_flow#the V1 settings show no account, subscription or sign-out` (part: the settings of the real app, opened from the profile, with the build's own account setting) |

## 21. Interface, language and accessibility

| ID | Given → when → then | R | Status | Proof |
|---|---|---|---|---|
| UI-01 | Translation files → compare → fr, en, ko have the same keys | H | ✅ | `seed/v1_content_matrix#fr, en and ko interfaces carry the same translation keys` |
| UI-02 | V1 screens → automatic analysis → no hard-coded displayed text | H | ✅ (the code under `lib/` is read as Dart source: no string written in the code in a text widget, a tooltip, a label, a hint, a screen-reader text, a dialog button, a share subject or an Android notification channel, nor a raw error shown as is (`$e`, `.message` of an error); a text built elsewhere and shown through a variable is not read (written limit); the two known texts, the not-found page and the import refusal, are translated since V1-06 and V1-10; the test tools and the DEV section of test and debug builds stay untranslated on purpose) | `unit/core/hard_coded_text#no V1 screen shows a text written in the code`<br>`unit/core/hard_coded_text#the analysis sees a hard-coded text`<br>`widget/screens/profile_stats_screen#an unreadable history shows a translated error` (part: the statistics screen showed the raw error)<br>`widget/screens/lists_screen#a failed creation keeps the dialog open` (part: the new list dialog showed the error's own text) |
| UI-03 | Each V1 journey → in English → no French text | H | ✅ (every V1 journey, from the first launch and its preparation: each tab, daily path, a list, its words and their edit and delete dialogs, the four modes to their summaries, statistics with sessions, reminder settings, a grammar lesson, Level 0, export and import with their message; displayed texts, tooltips and screen-reader labels; no French left on each screen, and some text of the chosen language on it (the tab bar alone can give it); texts written in the code are UI-02; the subscription screen is not V1) | `flows/interface_language_flow#English chosen in the settings leaves no French`<br>`flows/interface_language_journeys_flow#from the first launch leaves no French interface` |
| UI-04 | Each V1 journey → in Korean → no French text and no overflow | H | ✅ (every V1 journey, from the first launch and its preparation: each tab, daily path, a list, its words and their edit and delete dialogs, the four modes to their summaries, statistics with sessions, reminder settings, a grammar lesson, Level 0, export and import with their message; displayed texts, tooltips and screen-reader labels; no French left and no overflow on each screen, and some text of the chosen language on it (the tab bar alone can give it); texts written in the code are UI-02; the subscription screen is not V1. Grammar rule titles are content: the five of the Korean rules are still in English in Korean (`assets/seed/grammar/ko/rules.json`, to complete, Thomas's decision of 4 December)) | `flows/interface_language_flow#Korean chosen in the settings leaves no French`<br>`flows/interface_language_journeys_flow#from the first launch leaves no French interface` |
| UI-05 | Each button of the V1 screens → screen reader → an understandable name (V1-11) | M | ✅ (V1-11, 20 December: the icon-only tabs carry their name, read once; the theme choices of the settings keep their name and now their tap action; the front of a card is a named button; measured with Flutter's guideline on the five tabs (a locked lesson's bars included) and the screens opened from them: an empty then a filled list page and its menu, the set-up of a session, a write question, a wrong and a right answer, the summary, the Lists tab with a list of one's own, a card of the cards mode, turned, statistics after a session, the profile with a streak, settings, reminders, Level 0 and a grammar lesson; each screen measured down to its end, in the light and the dark theme; the voice and hands-free session screens and import are not walked) | `flows/accessibility_flow#the main tabs give every button a name`<br>`flows/accessibility_flow#the screens opened from the tabs give every button a name` |
| UI-06 | Each button of the V1 screens → measure → touch target ≥ 48 dp (V1-11) | M | ✅ (V1-11, 20 December: the home avatar and the theme choices keep their look in a 48 dp target, the lesson bars that open a list are 48 dp high, the audio choices of the settings wrap instead of shrinking, the empty states' buttons are 48 dp buttons, the choices of the home sheets (language pair, learning path) and of the daily path's review sheet are at least 48 dp high; same screens and themes as UI-05, plus those sheets and the daily path, measured one choice at a time as Flutter's size guideline skips a target it cannot see whole) | `flows/accessibility_flow#the main tabs give every button a name` (part: every button of the five tabs, in both themes)<br>`flows/accessibility_flow#the screens opened from the tabs give every button a name` (part: every button of the screens opened from the tabs, in both themes)<br>`widget/screens/home_sheets_accessibility#the home sheets give every choice a name`<br>`widget/screens/home_sheets_accessibility#the daily path and its review sheet give every choice a name` |
| UI-07 | Texts in light and dark → measure → enough contrast (V1-11) | M | ✅ (V1-11, 20 December: the New list button and the empty Lists button use the darker clay of buttons, the profile's warm figures are darker in the light theme and their small texts muted, the statistics' secondary texts follow the theme, the selected audio choice is white on the darker teal, the teal values of settings and reminders (listening time, reminder time) and the statistics' summary figures and session scores use darker colours in light and brighter ones in dark, as small text needs 4.5:1 (Flutter's guideline asks 3:1 of bold text from 14 dp, WCAG from 18.66 dp, so the statistics' figures have their own 4.5:1 check); same screens as UI-05, in both themes; measured with the test font, whose solid glyphs keep the measure stable; the set-up of a session is measured after a first scroll, as its "scroll to continue" cue covers the bottom on purpose until then) | `flows/accessibility_flow#the main tabs give every button a name` (part: every text of the five tabs, measured on screen in both themes)<br>`flows/accessibility_flow#the screens opened from the tabs give every button a name` (part: every text of the screens opened from the tabs, measured on screen in both themes)<br>`widget/screens/profile_stats_screen#every summary figure and session score reads at 4.5:1` |
| UI-08 | Library → keyboard only → everything is reachable (V1-11) | M | ✅ (V1-11, 20 December: Tab reaches each list, Enter or Space opens it, its menu is the next stop; the empty library's button is reached and activated by Tab and Enter; word rows since before; on the Lists tab, an empty and a filled list page and its menu, as on the other screens walked for UI-05, every element with a tap action takes the keyboard focus (a menu's barrier, closed by Escape, and text fields, focusable by nature, are not counted); a word row's tap on its text is a touch shortcut, kept out of the semantics, of its Edit button, which the keyboard reaches; activation by key is proven for the lists, the empty library button and the word rows) | `widget/screens/lists_screen#opens a list, its menu stays a separate stop`<br>`widget/screens/lists_screen#no list: Tab then Enter on the empty state button`<br>`widget/screens/list_detail_screen#word row edit and delete are usable by keyboard`<br>`flows/accessibility_flow#the screens opened from the tabs give every button a name` (part: every tappable element of the library takes the focus) |
| UI-09 | V1 screens → small screen and text ×2 → no overflow | M | ✅ (on a 320 × 568 screen with doubled text no walked screen overflows: home, the daily path, statistics, the profile (it overflowed until V1-06 removed its name and subscription card, V1-27), reminders, settings, lessons, a grammar lesson, Level 0, editing a word (edit mode and dialog, the new text on the page), the set-up of a session, the write, cards, voice and hands-free sessions to their summaries, export and the import message (V1-27); with the shipped fonts since V1-07 a list page keeps room for its words; checked in `flutter test` with the shipped fonts, not on a device) | `widget/screens/daily_path_screen#small screen and large text keep the path usable`<br>`flows/interface_language_journeys_flow#on a small screen with doubled text, a list page still shows` (part: a list page on a small screen)<br>`flows/interface_language_journeys_flow#none of the other V1` (part: the other V1 screens on a small screen) |
| UI-10 | Outside a session → Android back button → logical back, no surprise exit | M | ✅ (V1-25: on the root of each tab other than home, Back returns to home without closing the app; on home it closes the app, the standard Android behaviour; a stacked screen returns to the screen it was opened from) | `flows/navigation_flow#system Back on a tab root returns to home`<br>`flows/navigation_flow#system Back on home closes the app`<br>`flows/navigation_flow#system Back on a stacked screen returns to the previous one` |
| UI-11 | Unknown address → open → translated page (V1-06) | L | ✅ (V1-06: `NotFoundScreen` shows `not_found.title` and a button back to home, never the router error) | `flows/navigation_flow#an unknown address shows the not-found page` |
| UI-12 | Key screens → screenshot → identical to the reference | M | ✅ | `golden/lists_golden#a first launch shows the home screen` |

## 22. Bundled content

| ID | Given → when → then | R | Status | Proof |
|---|---|---|---|---|
| CONT-01 | Each starter list of the 6 directions → read → words present in both languages | H | ✅ | `seed/seed_catalog_validity#every studyable language fully covers the registry`<br>`seed/seed_catalog_validity#registry: list ids unique, concept ids unique` |
| CONT-02 | Each starter word → read → no empty translation | H | ✅ | `seed/seed_catalog_validity#every studyable language fully covers the registry` |
| CONT-03 | Each lesson → each interface language → texts present | M | ✅ | `seed/seed_catalog_validity#grammar curricula` |
| CONT-04 | Content texts in French, English and Korean → cross-review → each one reviewed by the other model in its current wording | M | ✅ (Thomas's decision of 21 December: the cross-review by Claude and Codex counts, no human proofreading; covers the words, examples, notes, lessons, Level 0, list names and the instructions of the grammar and Level 0 exercises, every `seed.`, `grammar.` and `script.` key is in, the other interface texts are not; the test proves that each text was reviewed, not that a translation is right: two models can share a mistake) | `seed/v1_content_matrix#every V1 content text was cross-reviewed in its current wording`<br>`seed/v1_content_matrix#a new, changed or removed text shows as not reviewed`<br>`seed/v1_content_matrix#content review manifest` |

---
