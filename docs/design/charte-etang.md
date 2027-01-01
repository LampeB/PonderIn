# Pond charter (charte étang, v8)

**Status: 🟢 decided by Thomas, in the app since 1 January 2027: its 13 PRs are
done, and the style before it is gone.** The screens kept for V2 (sign-in, link
import, social) have its colours too, without a redesign. The fixes and limits
written before it are still in [V3 — Card trail](v3-card-trail.md). Decision:
[pond charter in 13 PRs](../decisions/2026-12-29-pond-charter.md).

A calm pond. The learner moves from one leaf to the next, without hurry.
Paper cards rest on green-blue water; touching one sends slow ripples under it.
No mascot, no confetti, no league, no lives. The dragonfly of the logo is never
drawn or animated in the app; only the [app icon](#app-icon) keeps it.

![PonderIn logo: the name on teal water, its "o" is a lily pad with a lotus and a dragonfly](brand/ponderin-logo.png)

The teal of the [logo](brand/ponderin-logo.png) is not an interface colour.

## App icon

The lily pad of the logo alone, without the letters, with its lotus and its
dragonfly, as in the plan Thomas validated. The logo (1280 × 640) is too small for a 1024 px icon, so
[ponderin-icon.svg](brand/ponderin-icon.svg) redraws it as vectors; the icon
files below are exports of it, except the reminder icon.

- **iOS and Android 7.1 or earlier**: the whole drawing, opaque, at each size.
- **Android 8 and later**: two layers of 108 dp, `#water` (background) and
  `#lily` (foreground). The phone cuts its own shape: the lily pad is reduced to
  56 % (instead of 86 %) to stay in the circle of 66 dp that every shape keeps,
  and the rings to 67 %.
- **Reminders in the Android status bar**: `drawable/ic_notification.xml`, the
  lily pad and the lotus as one flat shape, drawn apart, since Android ignores
  the colours there. Only Dart names this file: `res/raw/keep.xml` keeps it in
  the release build, and `tool/inspect_apk.py` checks that it is there.

`test/unit/core/app_icon_test.dart` checks the files, their sizes and the
circle. After a change to the drawing, export every size again, and redraw the
reminder icon if the shape changed. `assets/images/ponderin-icon.png`, 288 px, is
the iOS icon reduced for the first launch and the opening.

## Five layout rules

They apply to every new or redone screen.

1. **One strong action per screen**: one filled terracotta button.
2. **What can be tapped shows it**: a button, an underlined word or a round
   arrow. Plain information never has a frame.
3. **Three sizes**: large card, quiet card (outline only, no paper), row. Never
   a grid of identical blocks.
4. **A number must help choose what to do.** Otherwise it goes to Pond or Me.
5. **Two small capital labels per screen at most**, header and tabs excluded.

The eight screens drawn before these rules (Path, Lesson, Quiz, Quiz summary,
Pond, List detail, Dive, First launch) keep their design; their PR brought them
closer to the rules at the margin.

## Colours

Every colour has a dark and a light value. The theme follows the setting
(light, automatic, dark), on every screen: no screen is always dark any more.

| Use | Dark | Light |
| --- | --- | --- |
| Water, radial gradient (centre 35 %, 22 %; stops 0, 55, 100 %) | `#234A42` `#1C3A33` `#14241F` | `#DCEBE5` `#C6DED5` `#B3D1C6` |
| Dive water, top to bottom | `#1F5E54` `#123F3A` (35 %) `#071F1D` | `#C6DED5` `#86B0A2` |
| Text on water | `#F7F2DF` | `#173A33` |
| Label and round arrow on water | `#E8B07A` | `#7A3509` |
| "Known" text on water | `#B5D88F` | `#345D25` |
| "To study" text on water | `#E2C08F` | `#6E4A20` |
| Paper (cards) | `#F3EBDD` | `#FBF7EF` |
| Inner paper (examples, listen button) | `#EAE0CE` | `#EAE0CE` |
| Text on paper, secondary text | `#2A2620`, `#5C564B` | same |
| Main button, small label on paper | `#9A4A14` | same |
| Underlined link on paper | `#8B3F0D` | same |
| Tab bar, selected tab | `#121D19`, `#E8B07A` | `#FBF7EF`, `#7A3509` |

**Green means known, brown means to study**, wherever a memory state is shown:
bars, dots, quiz swipe, summary, pond. On paper the text of these states is
`#345D25` and `#6E4A20`. Leaf fills in the Pond are `#5E8A4E` `#709E5E`
`#86AC61` (known) and `#8B6A43` `#9C7A4E` `#7A5A38` (to study). The leaves of
the **Path** show a lesson, not a memory state: `#709E5E` learnt, `#86AC61`
current, and for a closed lesson no fill, a dashed outline and its number in the
text colour of the water. A lesson that is open but not started
has a full outline and no fill. Lotus pink (`#EFB5AA`) stays in the flowers of the
grammar pond; it is never an action colour.

In the code: `PondPalette` (`lib/core/theme/pond_palette.dart`), given by the
theme, light or dark. A screen reads it with `PondPalette.of(context)`. The light
Dive water has a third stop there, `#B0CEC3` at 35 %, which lies on the gradient
of the table.

Contrast, computed with the WCAG formula on the least favourable stop of the
water:

| Pair | Dark | Light |
| --- | --- | --- |
| Text on water | 8.8 | 7.6 |
| Label on water | 5.1 | 5.5 |
| Known, to study on water | 6.2, 5.7 | 4.7, 4.8 |
| Text, secondary text on paper | 12.7, 6.1 | 14.1, 6.8 |
| Terracotta on paper, on inner paper | 5.3, 4.8 | 5.8, 4.8 |
| White on the main button | 6.2 | 6.2 |

Four limits come out of the same computation:

- **Dive**: only the text colour goes straight on that water (6.7 dark, 5.2
  light). Labels and state colours drop as low as 3.9 (dark) and 3.2 (light):
  put them on paper.
- **The tick or number on a filled leaf of the Path** uses the ink `#2A2620`
  (4.8 and 5.8), not the white of the mock-up (3.1 and 2.6). No text is written
  on the leaves of the Pond; the tick of a known word is in the same ink (3 to 1
  or more on its three greens).
- Green and brown leaves can have the same brightness (ratios from 1.0 to 2.4).
  **Colour is never the only sign of a state**: add a tick, a flower or bud, a
  word, or a text label. Screen readers always hear the state. The word pads of
  the mock-up have only their colour: in the app, a known word has a tick.
- Several leaf fills are too close to the water: greens down to 1.6 in light,
  browns down to 1.6 in dark. In both themes a leaf needs an edge at 3 to 1 or
  more.

## Type, spacing and shapes

- **DM Serif Display** for titles, **Space Grotesk** for text and buttons,
  **Space Mono** in capitals for small labels and tabs, **Noto Serif KR** for
  Korean. All are [bundled](bundled-fonts.md); a new weight needs its file.
- Text sizes: 13 (minimum), 16 (body), 20, 28, 40. Korean is never under 18 in a
  lesson or a quiz: its styles start at 20; the letter of a hangul exercise, 96, and
  the word of a hands-free card, 56, are outside the scale, like the names of the
  tabs, 10: five of them share the width of a phone. The mock-ups are drawn on a phone 260 px wide: do not copy
  their pixel sizes. In the code: `PondText` (`lib/core/theme/pond_text.dart`).
- Spacing: 4, 8, 12, 16, 24, 32, 48.
- Cards are matt paper with a thin edge and a soft shadow: no gradient, no
  gloss. The large card is tilted by 0.6° at most, never the others. Corner
  radii are those of `PondRadii`: sheet 20, card 18, block 14, button 12.

## Water and ripples

- At rest, nothing moves. A touch sends **two thin rings**, about 4 s each, the
  second 0.9 s after the first. They start from the centre and at the size of
  the touched element, and pass **under** the cards.
- In the Path and the Pond, nearby lily pads sway slightly as the ring passes.
- **The voice moves the water too** (Thomas, 1 January). In Aloud, while the
  learner speaks, waves leave the microphone and pass under the cards, and the
  round button swells like a membrane; both are stronger for a louder voice. In
  silence, nothing moves.
- Pale rings: `#F7F2DF` in dark, `#173A33` in light, partly transparent. A
  lesson's text sits on an opaque sheet, so no ring passes behind it.
- No ripple when the system asks for reduced motion or when the "Ripples"
  setting in Me is off; other transitions become a simple fade under reduced
  motion.
- Battery: no continuous animation (the ring of the analysis, in Aloud, turns only
  until the verdict), everything stops in the background or when
  the screen is hidden, `RepaintBoundary` around the water, no fragment shader.
- In the code: `PondWater` (`lib/presentation/widgets/pond_water.dart`) goes
  behind a screen, whose Scaffold needs a transparent background, and
  `PondTouch` around each card or button. Any other touch, the start of a scroll
  included, sends the rings from the finger. A ring ends 85 dp beyond half of
  the longest side of its element, at 22 % of the text colour at most: the text
  on water stays above 4.5 to 1 while one ring passes behind it. Labels and state
  colours, and the places where the rings of two touches overlap, can drop below
  it for a moment.
  At most two touches have rings at once. The waves of a voice come from
  `PondVoice` (`lib/presentation/widgets/pond_voice.dart`): about one every
  0.3 s, 1.8 s each, up to 150 dp, never stronger than a ring. They follow the
  same rules: none with reduced motion or with "Ripples" off. The button then
  still shows the voice: under reduced motion it keeps its size and its halos get
  stronger.

## Screens

Five tabs: **Today, Path, Pond, Lists, Me** (Aujourd'hui, Parcours, Étang,
Listes, Moi).

| Screen | What it shows |
| --- | --- |
| Today | One large card: number of cards waiting, list, duration, one button that starts the session **in one tap** with the last mode used, and "Change". Then the current lesson as a quiet card with its progress, and "Other activity" as a row. The language pair and the streak in the header, one plain line at the bottom ("You know N words out of M"). No statistics block |
| Prepare a session | Opened by "Change" or "Other activity". One screen, filled with the last choices: list, mode, number of cards, direction |
| Path | A winding path of lily pads, one per lesson, grouped by level; opens on the current lesson, whose card is open beside its pad. Touching another pad moves the card. A locked lesson shows its button greyed, then the vocabulary to learn first. When the learner studies Korean, the Level 0 groups are the first pads: optional, in any order. The hangul table is always at hand |
| Hangul exercise | One very large letter, four answers, then the verdict in words with the right reading. The other formats of [Level 0](map/niveau-0.md) keep their rules, in the same look |
| Lesson | One opaque sheet per part, examples that open on touch, a summary sheet |
| Quiz | The stack: touch to turn, swipe right for "I knew it" (green), left for "to study" (brown, "Not yet" today), the word doubling the colour. The answer then shows for a moment in a banner under the stack. Listen button on both faces, for the visible side (CARD-09) |
| Written quiz and exercises | No mock-up. The same stack for the typed quiz, where the card leaves after the answer is checked; the lesson exercises keep their formats on the same paper card |
| Aloud | One card and a large microphone with four states: ready, listening (it follows the voice), analysing (a ring turns around it), answer. Showing the answer and switching to the keyboard stay available |
| Hands-free | Readable from afar: one word, one state, one very large Pause button, with Repeat and Skip under it; paused, Resume and "Quit the session" |
| Quiz summary | Score bar, words to study in full first, then the known ones. One button towards the missed words, in Dive |
| Pond | Two ponds, chosen at the top, each with one sentence that says what a pad is and when it turns green: words (small pads under the name of their list, green with a tick when known, plain brown when to study) and grammar (large pads, open lotus when known, closed bud when to study). Touching a pad names it |
| Lists | The current list as a large card with its button, the others as rows with their progress. "New list", import and export stay |
| List detail | Words with their state; one button to study the words to review; "Edit" to rename, add, remove and reorder words, or delete the list |
| Dive | The long format, one word at a time: voice, a sentence, past mistakes, written check. Opened from Today and from the quiz summary. Always chosen, never imposed: everything is short by default |
| Me | Words known, rules, days in a row; My sessions; settings for learning (languages, reminders, stack size, voice) and display (theme, ripples, app language). The consents for the speech model and the online speech service stay |
| My sessions | History by day; each row opens the summary of the session |
| Reminders | Daily reminder and its time, streak warning, preview. Touching a reminder opens Today, ready to start |
| First launch | Icon, name, one sentence, the two languages with one link to change them, one Start button. Shown once, before the tabs |
| Opening | The splash and its messages, on the same water in both themes (no mock-up) |
| Not found | One sentence and one button back to Today |

Lily pads appear only in the Path and the Pond. Elsewhere the same green and
brown use plain marks: a bar, a dot, a tick.

## The 13 PRs

One at a time, each from an up-to-date `main`. Each one tests the behaviours it
changes and updates [behaviours.md](../tests/behaviours.md) and the matching
note of [map/](map/app-map.md) in the same PR.

| PR | Content | State |
| --- | --- | --- |
| 1 | This charter and the logo | done |
| 2 | One palette and one type scale, light and dark, contrast test, app icon | done |
| 3 | Pond background and ripples | done |
| 4 | Today, Prepare a session | done |
| 5 | Path, hangul exercise; the Lessons tab goes away | done |
| 6 | Lesson, the set-up of its exercises | done |
| 7 | Quiz stack, written quiz, quiz summary | done |
| 8 | Aloud, hands-free | done |
| 9 | Lists, list detail | done |
| 10 | Word pond and grammar pond; they replace the Progress tab | done |
| 11 | Me, My sessions, Reminders | done |
| 12 | Dive | done |
| 13 | First launch, Opening, Not found, removal of the old style | done |

**Each PR replaces its own tab only.** Nothing leaves the app before its
replacement is there.

### Points each PR must settle

**What a mock-up does not show is not removed.** A function of the app that is
missing from it stays, unless this charter says otherwise or Thomas decides. The
mock-ups (interactive page "Charte étang v8", kept in the project files, not in
the repository) show the look and change no rule of the app by themselves:

- **PR 4** (done, 30 December), what was settled:
  - One tap starts the **due cards** of every list, or the **list studied last**
    when nothing is due. The duration counts 25 seconds a card, rounded up, for
    the cards of that session (the stack size at most), not for every due card.
  - The app remembers the mode of the last vocabulary session, whatever opened
    it (HOME-19), and the choices of the last prepared one (SET-12). They stay on
    the device.
  - A session started from Today or prepared **never repeats a card** to reach
    the number chosen (SET-13). As before, a missed card is not asked again in
    the same session: its next date is brought closer.
  - A word is **known** once one of its cards has left the learning phase
    (HOME-20), the rule of the lists' progress.
  - "Prepare a session" replaces the general set-up **and** the three-choice
    sheet. The grammar set-up (rule, mode, number of cards) keeps its screen
    until PR 6.
  - The **Today's path** screen is removed: Today holds its three functions
    (review, a list, the lessons), see [Today's path](map/daily-chain.md).
  - The language pair in the header still opens the pair picker.
- **PR 5** (done, 30 December), what was settled:
  - The Path is the third tab, at `/path`; a lesson and a hangul group keep their
    addresses. The order of the tabs does not change yet.
  - A lesson still opens on its **prerequisite lists** (80 % overall, 70 % per
    list, [lessons flow](map/grammar-flow.md)): the closed card names its
    lists, not "after lesson 3" as in the mock-up.
  - The card of a locked lesson (Thomas, 1 January): its button is there, greyed
    with a lock, then "To open the lesson, learn this vocabulary first". Each list
    is a framed row that opens it, with a **ring**, the words known and how many it
    takes (14 of 20, or 16 when the lesson needs one list only), then a tick once
    there are enough. Several lists add their total. The **bar** is kept for the
    progress of an open lesson, so the two never look alike.
  - Four states, each with a sign besides its colour and a word for screen
    readers: learnt (filled, tick), started (filled, number), ready (full outline,
    number), closed (dashed outline, number).
  - The Path opens on the first lesson not learnt, the one Today shows. It opens
    there at once, without an animation.
  - The five Level 0 groups are pads, with their best score. The hangul table and
    the letters of each group open in a sheet; the separate course screen is gone.
  - **"Test this level"** is shown under Level 2, closed and still without
    lessons, although the [level test](map/level-test.md) does not exist (Thomas,
    30 December). It is marked "soon", and a tap says that the test comes later.
  - The sway is `PondSway` (`lib/presentation/widgets/pond_sway.dart`): a pad
    turns by 5° at most while a ring passes, never for its own touch.
- **PR 6** (done, 31 December), what was settled:
  - Each part of a lesson is one opaque sheet, with the place of the lesson, its
    title, the text, then its example or its quick check. "Previous" appears
    from the second part on.
  - An example opens its translation and its explanation in a sheet over the
    page. The mock-up colours the particle inside the sentence: the lesson texts
    do not mark it, so the app does not.
  - The **summary** shows the forms of the particles in a table when they change
    after a vowel or a consonant, then the whole rule and its examples. All of
    it comes from the texts already shipped.
  - No word is cut on a small phone with doubled text: "Previous" goes under the
    main button, the forms of the particles go one under the other, and the title
    of a sheet takes the whole width.
  - Hangul inside a text in another language (a sentence, the title of a lesson,
    a choice) is shown at 20 or more, in the Korean serif, so that it never
    falls under 18. With the interface in Korean, Korean is the reader's own
    language and keeps the style of the other texts.
  - The set-up of the exercises has the look of "Prepare a session" and shares
    its parts: the lesson, the mode, the number of cards. Unlike a vocabulary
    session, **neither the mode nor the number is chosen in advance**: cards to turn never raise
    the mastery of a lesson, while written and spoken answers do, so the mode of
    the last session is not taken over.
  - In the choice of the lesson, the summary opens from an eye beside each open
    lesson; it is no longer a step to go through.
- **PR 7** (done, 31 December), what was settled:
  - The two grading buttons stay under the turned card, beside the swipe
    (CARD-03, CARD-04). Whether they stay for good is Thomas's choice. A card can
    now also be graded with the arrow keys and with two named screen reader
    actions, so that no one depends on the buttons.
  - The left swipe keeps the word "Not yet". The button and the swipe say the
    same thing.
  - The **written quiz** has the same stack: the field is on the card, then the
    verdict takes its place. The card leaves on "Continue". When the keyboard or
    a large text leaves no room, everything is on one sheet that scrolls.
  - The **summary** is the same for the four modes. A word asked in both
    directions counts once, and is known when each of its cards was answered,
    and rightly. The percentage, the count and "Restart" stay, although the
    mock-up omits them.
  - The button towards the missed words opens Dive since PR 12. A grammar session
    does not offer it: its exercises are not words. The mock-up says that these words come back
    tomorrow: the app does not, since the date depends on each word.
  - A word too long for its card gets smaller, down to the size of a title (20),
    so that it is not cut on a narrow screen or in large text.
- **PR 8** (done, 31 December), what was settled:
  - **Aloud**: one card and one large microphone, not the stack of the other
    modes. What the speech engines do stays under the microphone, and the words
    being heard are on the card.
  - The **verdict** is a card whose paper takes the green or the brown of the
    state, with a mark and a word. In Aloud it says what the app heard, reads
    the answer on demand and waits for "Continue", as in the mock-up (it went by
    itself before, VOICE-25); in Hands-free it fills the page, to be seen at a
    glance, and goes by itself. The ink and the colour of the state are the only
    ones read on it (4.7 to 1 or more).
  - **"Quit the session"**, in the pause of Hands-free, leaves as the cross does:
    the answers already given are kept, there is no summary and the session is
    not in the history (HF-26; behaviour and name decided by Thomas on 31
    December; the mock-up said "End the session").
  - The word of Hands-free is at 56, beyond the type scale, as it was: it is read
    from afar. It gets smaller for a long word.
  - Nothing pulses by itself any more: the listening microphone has two halos,
    still in silence, and the reading glow is gone. Only what measures moves: the
    bar of the time left, the state of a speech engine, the download of its model
    and, since 1 January, the level of the voice.
  - The keyboard that replaces the microphone is the field of the written quiz.
  - The two questions about the speech engines, before the session, kept their
    look until PR 13.
- **PR 9** (done, 31 December), what was settled:
  - The large card is the list **studied last in the pair on display**, or the
    latest list when that pair has none. The other lists, of every pair, are
    rows, latest studied first. The menu of each list is gone from this screen:
    rename, delete and export are in the list itself.
  - That card stays **small** (Thomas, 31 December): the name, one line with the
    known words and the pair, the bar and the button. An arrow opens the list.
  - A word is known by the rule of Today (HOME-20). The bar and "8 of 12 known"
    replace the percentage.
  - **One button studies the list** (LIST-18): the words to study, both ways, in
    the last mode used, without a set-up. It says how many it will ask: a list
    too long for one session says "Study 20 cards" (the stack size of Me since PR 11), a short list wholly known
    says "Review the list". Hands-free and the set-up with every choice stay in the
    menu and in Prepare a session.
  - **"Edit" opens the edit mode** of a list: rename, change or delete a word,
    move it, delete the list. Each word has one "…" button, with everything that
    can be done with it, moving included. Its row can also be held, then dragged;
    no text explains it (WORD-17).
  - The **order of the words** is that of the list, of its new words in a
    session and of its export. It [stays on the
    device](../synchronization.md#order-of-the-words).
  - The translation of a word is **under it**, in both modes and on every screen
    size, so that Hangul is not cut in the middle.
- **PR 10** (done, 31 December), what was settled:
  - The Pond is at `/pond`, in the place of Progress.
  - It shows the pair on display: one leaf per word of its lists, the oldest
    list first, with the figures of Today (HOME-20). A rule is known once its lesson
    is learnt.
  - The leaves of a list lie **under its name**, with its words known out of its
    words, and one sentence under the two buttons says what a leaf is and when
    it turns green (Thomas, 1 January, out of three mock-ups: a hundred like
    leaves with nothing between them could not be understood). The grammar pond
    has the sentence only, its few rules are not grouped.
  - The **second sign** of a known word is the tick of the lists and of the
    Path; a word to study has none. The figures at the top show both leaves, and
    serve as the key. To confirm with Thomas in his review.
  - Touching a leaf rings it and names it on the card at the bottom: the word,
    its translation, its state, its next review when it is known, its list; for a
    rule, its lesson. The mock-up also counts the recent mistakes: that is in
    Dive (PR 12).
  - The leaves drift a little from a grid, always in the same way, so that each
    keeps a target of 48 dp and is built only when it comes into view.
- **PR 11** (done, 31 December), what was settled:
  - The **five tabs** have the order and the names of the
    [table of screens](#screens). Me keeps the address `/profile`.
  - **Me** counts the words and the rules *known*, with the figures of the
    Pond, not the words *mastered*: these are in My sessions. The languages are
    changed there with the sheet of Today.
  - The **statistics screen** is gone. My sessions keeps its totals in one line,
    and its chart of mastered words on a sheet, behind the row "Mastered words".
  - The summary of a **past session** shows its words: they are kept on the
    device since database version 19
    ([synchronization](../synchronization.md#words-of-a-past-session)). A session
    from before says that its words were not kept.
  - The **stack size** is that of the sessions started in one tap, from Today
    and from a list; Prepare a session keeps its own last choice, and
    hands-free from the menu of a list its 10 cards. The
    **Ripples** switch stops the rings and the sway of the pads.
  - A **reminder** opens Today, except during a session, a hangul exercise or a
    lesson, which goes on, or while a dialog is open.
  - The row of the reminders in Me gives the time of the daily reminder, or 20:00
    when only the streak warning is on.
  - The hidden **test tools** and the **STT lab** open from Me, still limited to
    test and diagnostic builds. The sign-out shows only with accounts (V2). The
    avatar and the subscription have no place in Me: V3 decides where the
    subscription goes.
- **PR 12** (done, 1 January), what was settled:
  - **Two entries.** On Today, the underlined "Dive into these words" under
    Start: the words that Start would ask, each once. On the quiz summary, the
    main button: the missed words, in place of the normal session of PR 7. A
    past session and a grammar session do not offer it.
  - Dive **is not a session**: it changes neither the review dates nor the
    history nor the streak. The word is on screen during the check, so a right
    answer proves nothing.
  - It shows only what the device holds, and no text is generated. A word
    without a sentence has no sentence card.
  - The **trail** is the number of mistakes of the last 7 days, in both
    directions. The mock-up also names the word it is confused with: the app
    does not keep the wrong answers, so it cannot say it.
  - The **check** never blocks: "Next word" is always there. No duration is
    shown.
  - The tab bar is hidden, as in a session, and a reminder touched meanwhile
    does not close Dive.
- **PR 13** (done, 1 January), what was settled:
  - The **first launch** shows on a phone that holds no work: no answer, no
    session, no hangul exercise, no list of one's own. It asks for no account and names none: "I
    already have an account", drawn in the mock-ups, stays hidden until V2
    (OFF-02, OFF-12).
  - **Start** prepares the starter lists of the pair chosen, and only those
    (OFF-03). It then opens the Path on the alphabet when the learner studies
    Korean, Today otherwise. The later launches open Today. This destination was
    put to Thomas on 1 January.
  - Left before Start, it shows again at the next launch. A reminder touched
    meanwhile does not close it.
  - Its sentence names no language, as the pair is not always French and Korean.
    One link changes the two languages, with the sheet of Today.
  - The **opening** is the same page without the card: the bar is its only
    movement, and a failure shows its message and "Try again" in its place.
  - The plain buttons, with an outline, no longer have a pale ground: the water
    shows through, as rule 3 says.
  - The screens kept for V2 behind the accounts switch (sign-in, link import,
    social) have the colours, the type and the water of the charter, in the
    layout they had: V2 draws them again.
  - Exporting progress is still an open question ([V1
    plan](../plans/2026-11-29-offline-v1.md)).

## What this charter replaces

All the PRs are done: the second column is history.

| Document | Replaced by the PRs above | Kept |
| --- | --- | --- |
| [V3 — Card trail](v3-card-trail.md) | Dark plateau in both themes, palette, continuous ripples, plateau layout | Fonts, paper, terracotta, accessibility and scrolling fixes |
| [Interaction language](map/interaction-language.md) | Only "no tilted card outside the quiz": the large card may tilt slightly | The zoom from the touched element, the stack kept for reviews, the example popup, announced scrolling. The zoom is a transition; the **Dive** screen is another thing |
| [Course](map/course-home.md) | One node per group of lessons, with "?" and a book | Levels 1 to 6 and Level 0, never A1 to C2 on screen |
| [Navigation](map/navigation.md) | Tab names, separate Vocabulary, Lessons and Progress tabs, streak and avatar in a general header | Five equal tabs, hidden during a session, Back returns to the real entry point |
| [Today's path](map/daily-chain.md) | Its screen, by Today (PR 4) | The plan frozen each day stays an idea, not built |
| [Free practice](map/free-practice.md) | The three-choice sheet, by Prepare a session | Its rules on sources, playable cards and errors; the number of cards becomes a choice |

## Checks for every PR of the series

1. Text at 4.5 to 1 or more, large text and icons at 3 to 1, measured on the
   rendered surface, in both themes.
2. Touch targets of 48 dp, a visible reaction to touch, a name for screen
   readers, everything reachable with a keyboard.
3. No overflow at 320 × 568 with doubled text, in French, English and Korean.
4. Reduced motion respected.
5. Golden captures updated for the screens changed.
