# Navigation & tabs

**Status: 🟠 proposed — to vet**

> **30 December 2026, pond charter PR 4.** The home tab is called **Today**. Its
> header carries the language pair, which opens the pair picker, and the streak;
> the avatar is gone, the profile stays one tab away. The plateau, its "My
> path" sheet and the Today's path screen named below no longer exist.
>
> **30 December 2026, pond charter PR 5.** The third tab is called **Path** and
> replaces the Lessons tab, at the same place.
>
> **31 December 2026, pond charter PR 10.** The fourth tab is called **Pond**
> (`/pond`) and replaces the Progress tab, at the same place. The statistics and
> the session history (`/stats`) are opened from the profile
> (replaced the same day by PR 11, below).
>
> **31 December 2026, pond charter PR 11.** The tabs are Today, Path, Pond,
> Lists, Me, in this order. **Me** (`/profile`) replaces the profile and the
> settings page; **My sessions** (`/sessions`) replaces the statistics, and each
> session opens its summary (`/sessions/:sessionId`). The voice settings have
> their own page (`/voice`).
>
> **1 January 2027, pond charter PR 12.** The **Dive** screen (`/dive`) opens
> from Today and from the quiz summary, and goes back there. Like a session, it
> hides the tab bar. It has nothing to do with the "dive" transition below.

## Decided (user, 2026-08-07)
- One GENERAL header and one GENERAL footer menu, shared components
  added to screens — no custom chrome per screen
- Header + footer HIDDEN during active sessions and celebrations
  — sessions keep their own minimal chrome
- **Footer: 5 equal slots, NO big central button**:
  Vocabulary (lists + CRUD) · Grammar *(renamed "Lessons"
  2026-08-13 — "grammar" is misleading depending on the language)* · Study
  *(renamed "Course" 2026-08-13 — "Study" did not set
  this tab apart from the two others, which are also used to study; the name
  now matches what the screen shows: a route with nodes + today's
  path + position)* (wired to quiz + lessons — new screen, the current one
  is too cluttered) · Progress (all progress: grammar
  unlocks, vocab, grammar progress, CEFR…) · Friends (invite/
  remove, list, friends' progress…)
- **Header: language picker · streak · avatar**; the avatar opens the
  GENERAL MENU (Settings, payment options, avatar choice,
  sign-out, etc.)

- (validated 2026-08-07) Study = landing tab, contains the
  Today's path card + progress card + course + Free practice entry
- (validated 2026-08-07) Word families hosted under Vocabulary;
  the Grammar tab can START a drill from a sheet
- **V0 (2026-09-12)**: Friends is postponed. Its slot is temporarily taken
  by **Profile**; the V0 footer therefore keeps five equal slots:
  Course · Vocabulary · Lessons · Progress · Profile.
- The five tabs are keyboard-accessible and expose their selected
  state. Their height follows the labels and enlarged text; they
  keep five equal widths without shrinking the text size.

## Proposed — not yet vetted (Claude)
- `sub` header (details + S18): back · title · one contextual
  action; session chrome: ✕ · progress · counter · pause
- Active footer item tinted clay; never a red badge (a discreet dot
  on Friends at most); the notifications bell disappears
- Mode sheet kept, opened from the S18 steps and Free
  practice

## Decided (user, 2026-08-13) — contextual back, never a fixed screen
- The back button (‹/✕) of a screen reachable through SEVERAL paths
  (e.g. S4 lesson, S5 drills, Mix — reachable from the cluster
  sheet AND from today's path) must return to the real ENTRY
  point, never a hard-wired destination
- Bug found in the playground: back always returned to the
  sheet even when coming from today's path — fixed (`returnTo`
  pattern, already applied to the S6 summary via `vOrigin`, generalised to
  S4/S5/Mix)
- Cross-cutting principle for the real implementation (go_router): the
  navigation stack must reflect the real entry point, not a
  default tab — probably the same root cause as the Notion ticket
  "Bug: system back exits the app from pushed routes" (routes
  pushed inconsistently), to check together on the code side
- From "My path" on the plateau, "Create a list" and "My lists"
  open the library on this contextual stack, including when the
  local read of the lists has failed. Back returns to the plateau. Choosing
  a global tab keeps its tab-switch semantics.
  The standalone "My lists" tile follows the same contextual back. The actions
  of the sheets use the router captured when they opened; they do not
  depend on a tile rebuilt behind the sheet surviving.
- The header pair picker exposes name, action, role and selection
  on a single accessible node. The tick and the flag stay decorative;
  the announced selection follows the persisted pair on reopening.
- On mobile, with accounts (V2), the app's `app_links` dispatcher alone
  handles the Auth callbacks (V1 declares no link, V1-05); the automatic Supabase observer is disabled on that
  platform. A PKCE code is exchanged only once, even when the native
  replay of the initial link happens. An Auth refusal stays recoverable and does not interrupt
  imports. The SDK keeps redirect handling on the Web.

## Decided (user, 2026-09-11) — "dive" navigation transition
- Opening a destination from a tile, a row or a control gives
  the impression of **diving into the touched element**: the source element
  expands towards the screen that opens, then back reverses the movement towards
  the real source.
- This principle applies to lists, levels, sheets, settings and quiz
  setup. These screens are not built as stacked or
  tilted cards: the stack is reserved for the moment of reviewing flashcards.
- Respect `prefers-reduced-motion` (simple fade) and never slow
  navigation down to the point of making it less direct. See [[interaction-language]].

## To decide 🔴
- (nothing — full model validated)

Links: [[course-home]] · [[free-practice]] · [[library]] · [[progress-tracking]] · [[interaction-language]]

## V1 routes, tabs and settings (V1-06, 19 December 2026)

V1 has no account, no subscription, no AI and no share link
([decision of 28 November](../../decisions/2026-11-28-offline-v1-and-release-phases.md)).
Everything below follows `AppConfig.accountsEnabled`, which is off in V1:
turning it back on in V2 restores each item (its tests run with the flag
on), with two exceptions. Custom links (import, sign-in callback) come back
only if V2 keeps them (V2-02, V2-16) and adds their Android and iOS
declarations back: with the flag alone, the app listens but receives no
link. The subscription offer left the code with the store SDK (V1-05) and
comes back with V3. Its upgrade actions, its `/paywall` pushes
and the free-plan caps follow `AppConfig.subscriptionsEnabled`, off in V1
and V2. Hiding is not the only measure: the routes are absent, the caps are not
checked, and V1-05 removed the store SDK and the link declarations
([native boundary](../../decisions/2026-12-19-v1-native-boundary.md)).

- **Tabs**: five equal slots (Today, Path, Pond, Lists, Me). No
  Friends tab.
- **Routes**: `/social`, `/paywall` and `/import` (shared-link import) do not
  exist. The subscription offer screen left the code with the store SDK
  (V1-05); V3 brings it back. `/welcome` and `/auth` redirect to the start (V1-04). A new install
  stops at `/first-launch` ([onboarding](onboarding.md)). An unknown or
  removed address shows the not-found page: a translated message
  (`not_found.title`) and a button back to Today
  (`not_found.home`), never the router's raw error.
- **System Back** (Android, V1-25): a stacked screen returns to the screen it
  was opened from; the root of a tab other than home returns to home; home
  closes the app, with no confirmation (standard Android behaviour).
- **Links**: none. The app declares no `ponderin://` link (no Android intent
  filter, no iOS URL scheme) and does not listen for one (V1-05).
- **Me**: words known, rules known, days in a row and the longest streak; My
  sessions; learning (languages, reminders, stack size, voice and listening);
  display (theme, ripples, app language), plus the STT lab in diagnostic builds.
  No name, no `@username`, no subscription and no sign-out: the name and the
  sign-out come back with accounts.
- **Voice and listening**: speed, pitch, tolerance, listening time and speech
  engine. On Android, it also has a "Speech model (142 MB)"
  row: the consent to the Whisper download (V1-23). It shows Off until the
  user allows the download. A voice or hands-free quiz under Race says that the
  model is missing and asks before the session starts, even after an earlier
  yes, but not after a refusal; a closed dialog saves nothing, so the next quiz
  asks again. After a yes, the session waits behind a dialog with the progress,
  until "Start", or "Start without waiting" (VOICE-30). Under the row, one
  line tells where the model stands: the next voice session offers the
  download, percentage, installing, installed, or the reason of a failure with
  "Try again" (VOICE-17, VOICE-18). The first note shows only under Race, and
  with the row Off only "installed" shows. A voice or hands-free quiz under
  Race shows the same line, except the first note; "installed" shows only on
  the card where the installation ends. Setting the row to Off stops a download
  in progress; a failure already told stays until "Try again" or a restart.
  The next row, "Online speech service (Google)", also on Android, is the
  consent to send a spoken answer to the phone's speech service after the
  engine that listens on the phone failed, or when it has none (VOICE-19); told to stay offline for a language installed in it, that service needs no consent (VOICE-22). It shows "Stay offline" until the learner
  accepts, there or in the question a voice or hands-free quiz asks once.
- **Lists**: no AI translation in the add-word dialog, no "AI suggestions" nor
  "Share link" in a list's menu. Export and import of a
  file stay.
- **Caps**: no commercial cap (lists, words per list); the 4th list is
  created like the others (`commercialLimitsProvider`).
- **Offline banner**: none. V1 works the same with or without network, and
  the banner spoke of syncing, which only an account does.
- **Home avatar**: none since 30 December 2026 (pond charter, PR 4).
