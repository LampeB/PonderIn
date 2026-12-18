# Local and remote synchronization

The app uses SQLite as the read source and the `isSynced = false` columns as
the durable queue of outgoing writes.

## Writes

- The session summary passes the account and the civil day the session ended
  to `record_study_day`. PostgreSQL locks the account's profile, records each
  day only once and merges adjacent days into intervals.
  A day that arrives later can complete a streak without moving back the most
  recent date. The record never goes down. Migration 022 carries over the
  existing streak from its last date and its length.
  Deleting the profile, including during a Patrol reset, deletes these
  intervals.
  The summary writes the history and the civil day captured for the account in
  one SQLite transaction. The end of the quiz, sign-in and the network coming
  back retry the pending days. Only the acknowledgement of `record_study_day`
  closes a date; a lost response can be replayed and several quizzes on the
  same day share a single entry. Confirmed rows stay deduplicated.
  SQLite migration 14 keeps the old history without deriving a civil day from
  a timestamp whose original time zone was not kept.
  A failed local transaction keeps the summary shown but does not mark the day
  as studied, does not remove its reminder and sends no RPC for an unconfirmed
  write. The remote response only enriches the active account.
- The streak shown (home, profile, statistics) is computed on the device
  ([decision of 4 December 2026](decisions/2026-12-04-offline-streak.md)): the
  profile's chain as the server last confirmed it, extended by the local study
  days, sent or not. It stays shown as long as its last day is today or
  yesterday, then becomes 0. The current day is read again at midnight and
  when the app comes back to the foreground. The server stays the shared
  record: the days are replayed to it as above.
  In V1 (no account), the streak counts only the local study days
  ([local identity specification](plans/2026-12-18-local-identity.md),
  decision 3).
  General principle: compute locally, then sync with the server.
  When reminders are restored, whether the current civil day is present is
  read for this account in SQLite, including acknowledged dates. An old
  session timestamp is not converted into the current time zone to claim that
  a day was studied. The history from before SQLite 14 stays available; only a
  civil date confirmed locally or in the profile can remove that reminder.

- Repositories write locally. `PushSync` alone is responsible for sending
  lists, concepts, variants, progress and events.
- The drain first looks for pending rows, then their parents, with indexes
  dedicated to the status and the account. SQLite 15 installs the same indexes
  on a new database and after migration, keeps the chronological indexes and
  only replaces the old status indexes that became redundant. A pending grade
  does not rescan the whole acknowledged history or all the children of synced
  lists. The holds on historical sharing still apply.
  Their check starts from the variants of the pending progress/events, then
  resolves their parents by key; the list identity carried by an event is also
  an independent hold, even without a local variant.
- The shell starts a push after a local change (300 ms batching) when the
  network is available, at sign-in and when the network comes back. A
  transport failure stops the current pass and leaves the writes pending. A
  trigger received during that pass opens a new pass after the failure. A
  refusal attached to one row lets the other writes go on. Dates sent to the
  server are explicitly in UTC.
- A PostgREST push has 15 seconds, including the reads needed for its
  canonical acknowledgement. The timeout keeps the local version in the queue
  and releases the callers waiting for the list to be sent so they can share
  it.
- PostgreSQL migration 016 checks the order of each installation's writes for
  a list, a concept, a variant, a progress row or an event. SQLite assigns the
  durable number after checking that the version sent is still the version in
  the queue. PostgreSQL refuses an old number in the same transaction as the
  write, even after a change made by another device. The client requires the
  016 protocol for every mutation, including an import change. When an
  imported copy already exists and its fields have gone back to their base
  value, the acknowledgement confirms the canonical row by validating the new
  number. An earlier rename whose request timed out can no longer apply, and
  the fields changed on another device stay intact.
- The trigger listens to the local mutations committed by SQLite for the
  active account. A new edit of a row already pending wakes the queue.
  Acknowledgements, restores and other accounts' mutations start no push. The
  `isSynced` columns keep the backlog after a restart and until the network
  comes back.
- Production pushes are filtered by the signed-in user, including the concepts
  and variants tied to their lists. Share-token and progress lookups are also
  isolated per account.
- PostgreSQL migration 015 qualifies the IDs of lists, concepts and variants by
  owner. Parent keys, acknowledgements, public visibility and audio attachment
  use that same owner. It keeps the IDs already recorded and extends the
  progress key to the identity of the variant's owner. It goes with the
  version of the client and of the audio function that send these keys.
- If two accounts share the same SQLite file and receive the same remote ID,
  SQLite assigns a distinct local ID to the second account. The mapping
  persists for pull, writes, progress, events and audio.
  The reservation only looks at the candidate keys, grouped for imports and
  seeding; another account's full cache is not loaded.
- The queue sends each list before its concepts and variants, then sends the
  progress and the events. After a variant's acknowledgement, audio
  provisioning runs in the background, one request at a time and with 256
  distinct variants waiting at most. A failure or a full audio queue leaves the
  device's speech synthesis available. SQLite adopts the canonical path if the
  variant, its word, its language and its parents are still valid. The
  request uses the session of the owner captured when it was queued. An
  account change invalidates the response and stops the remaining requests
  from leaving under the new account.
  The scope captures the session at queue time, not only its account ID.
  A→B→A reactivates neither an old request nor its SQLite adoption; a refresh
  within the same session stays valid.
  A path that exactly matches the catalogue's canonical reference does not
  open a rendering request. An edited spelling must have its own user path;
  a missing clip keeps the TTS fallback.
  Changing the path starts no new push.
- The acknowledgement marks a row as synced only if all its fields still match
  the version sent. A change made during a push therefore stays pending. List
  details and open words follow canonical changes in SQLite.
  Acknowledgements that only change the outgoing status do not restart their
  reads.
- PostgreSQL migration 014 protects deletions on ordinary writes and on
  imports. A deleted list, concept or variant stays deleted. The server locks
  the parents while a child is written and returns the canonical deletion if
  a device tries to edit a deleted branch. The app applies the
  acknowledgement to the local branch and removes the hidden progress in the
  same transaction.
  The client deletes vocabulary through these tombstones. Physical deletion is
  reserved for the server. From migration 020 on, it permanently removes the
  identity of the list, concept or variant for that owner. PostgreSQL also
  refuses a push concurrent with the purge. The queue reads the canonical
  tombstone after that refusal and applies it in SQLite with the same rules as
  the other deletion acknowledgements.
- A share sends the targeted list and checks the acknowledgement of its token
  and of all its words before opening the system share sheet. A global push in
  progress shares the same work for that list. Other lists, progress, events
  and audio play no part in that wait. Imported copies stay private until
  their own publication.
  The account, the repository and the session are captured before the waits.
  A sign-out or a session change cancels opening the system share sheet, even
  if the same account signed in again before the push ended.
  A mere enrichment of the current session's profile does not cancel it.
  The JSON export applies the same guard before opening the system share
  sheet; each preparation has its own temporary folder.
  The native share sheet also receives the valid anchor of the triggering
  control, re-evaluated after preparation. A native refusal, including the
  iPad popover, stays recoverable after publication; it does not remove data
  already committed.
  A SQLite error during preparation, the targeted push or the final check also
  returns a recoverable failure. It keeps the writes and acknowledgements
  already committed and does not open the native share sheet; a retry resumes
  from this durable queue.
- The import provenance (`imported_from_share_token`) is distinct from the
  unique public token. It is written atomically with the copy and is used for
  deduplication per account. New imports use a UUIDv5 derived from the
  account and the token. The children's UUIDv5s derive from their source IDs
  and their imported parent. If the user imports again after a local
  deletion, they get a new generation. If several copies already exist, the
  lookup finds the oldest one still active and breaks ties on identical dates
  by ID. Each copy and its edits stay available.
- SQLite 13 keeps ambiguous historical tokens in a durable hold.
  It also picks up the tokens that SQLite 11 or the server had stored as
  provenance on historical lists. Modern imports keep their provenance,
  including with a SQLite alias for their remote UUIDv5. A historical
  publication is recognised on an active public list if the owner, the remote
  ID and the token match. The same proof on another identity establishes the
  copy's provenance, including for two lists of the same account. The pull can
  confirm a publication, and the queue or opening the link can complete the
  matching.
  Local changes keep priority, especially visibility changes and new explicit
  publications. After matching, a pending edit is applied field by field to
  protect the other remote metadata. Offline, on error or without proof, the
  token stays on hold and the branch stays available locally. An explicit
  sharing change or a deletion can be sent. If the link has already been
  overwritten on the server and its source has disappeared, its nature stays
  undetermined.
  Confirming the token identifies the list; it does not establish the origin
  of all its metadata differences. Before an edit, SQLite keeps the local
  reference version and computes the patch from the changed fields.
  Historical differences without a reliable base stay visible and kept on the
  device, including after acknowledgement, recovery or restart, without being
  sent as certain changes. A later edit of those fields can be sent. An edit
  base already known is not replaced by the latest network response when the
  token is confirmed.
- Local migration 12 keeps a durable base for every creation that comes from a
  link. If the row already exists on the server, the push applies only the
  fields the user changed. The acknowledgement takes the remote version and
  reapplies, in the same transaction, the local changes made during the
  request. These changes stay pending and are sent again field by field after
  an outage or a restart. A confirmed remote deletion removes the local branch
  and its progress.
- A progress row is identified by `(user_id, variant_id, direction)`: new
  cards use a deterministic UUID and the remote push upserts on this business
  key. Recovery keeps a pending local edit and does not create a duplicate
  when another device has an old UUID.
  A new reference must point to an active variant in an owned or visible
  branch. Unchanged historical references can still be modified.
- In the challenges schema, a new reference must point to an active list
  visible to the person writing. Result updates stay allowed when the
  participants and the reference are unchanged.
- A list visible to friends requires a confirmed friendship. The server
  records the sender of the request, then only its recipient can accept it.
  Migration 024 makes active concepts and variants inherit the visibility of
  their list, with the owner key in each relation. Withdrawing consent closes
  the following reads. No tombstone of the branch is visible to third parties;
  the owner keeps their sync reads. This read sharing grants no write right.
  Accepting and adding the friendship happen in one transaction.
  Historical friendships stay visible in the social list. A new accepted
  request is needed to give them access to friends' lists.
- Each grade computes FSRS from the current progress, in the transaction that
  records the answer. Two passes of the same card increment the counters and
  apply the successive transitions, even if the quiz loaded both cards at the
  same time. The quiz feedback uses the interval actually recorded. For a
  first grade, reserving an alias checks only the candidate primary key.
  Retention is computed with the grading instant provided. On recall, the new
  stability keeps the stability already gained and its gain, including for
  correct answers repeated on the same day. The short-term factor and the
  existing parameters do not change. The recall computation follows
  [the reference formula](https://github.com/open-spaced-repetition/fsrs4anki/wiki/The-Algorithm/9f693608f651bf27d742082f868e27c5e12dafe0).
  An old zero stability is still handled by the existing guard at the next
  computation, without resetting the counters or the history. This catch-up
  does not rebuild a stability already lost for lack of a suitable history.
  List creations also capture their seeder and their session before writing.
  A success already recorded stays in its account; it does not trigger
  seeding, a preference or closing a dialog in a later session. Imports keep
  this scope during the file picker and its read. A covered modal waits until
  it is current again.

## Remote recovery

- Unsynced local metadata is not replaced by a live remote copy. The other
  children keep being restored, though.
- SQLite 16 keeps a monotonic clock and the last revision per local identity
  and branch, with no per-event history. The triggers include writes, ACKs,
  deletions and old/new ancestries in their transaction; a rollback does not
  advance committed markers. These markers publish no outgoing or UI
  notification.
  The pull captures a marker before the remote data reads, then loads only the
  identities of the payload and the revisions concerned.
  In the apply transaction, the targeted revisions are read before any write of
  the batch, so that its own updates are not mistaken for an edit made during
  the I/O. It also keeps an ACK that arrived on its own after the capture and
  a progress row whose variant is not local yet.
  A remote deletion waits for another pull if a row of the affected branch
  changed in the meantime. The attempt stays incomplete as long as that
  deletion is postponed.
- A remote list deletion invalidates its concepts and variants and removes the
  associated local progress. Old remote progress must not bring deleted cards
  back. Deleting a concept locally removes its progress in the deletion
  transaction and keeps its tombstone in the outgoing queue.
- The word count follows the active concepts after a restore or the
  acknowledgement of a deleted concept. This recount frees room in the local
  quota and keeps the metadata waiting for its own push. If recovering the
  concepts fails, a list already local keeps its counter.
- After the content is restored, a joined query identifies the variants still
  active. Identical progress rows are ignored and the other updates are
  grouped in the pull's transaction. If a progress row arrives before its
  variant, SQLite keeps it with the cursor and re-evaluates it after the
  content of the following phases, including after a restart. The
  `readRevision` marker goes with these pending progress rows; the old
  `localAtRead` checkpoints stay readable and protected.
- Authentication, including a sign-in from the welcome screen, triggers
  recovery, then idempotent seeding, before the board.
  Callers in the same session share the recovery in progress. A profile
  enrichment keeps the same attempt. An incomplete recovery keeps the data
  received and stays waiting for a new attempt. Local seeding and opening the
  board stay available offline. A 15-second budget covers the whole remote
  read. A transport failure or a timeout stops the next reads and keeps the
  pages already received. SQLite records the cursor with the applied pages so
  that the retry moves forward after a delay or a restart. PostgreSQL
  migration 017 numbers the committed changes per account. If the number has
  moved since the start of the walk, SQLite goes on with paginated windows of
  changed lists, their contents and changed progress. The cursor and the
  catch-up bounds persist between attempts. A deletion or an insertion behind
  the ID cursor thus joins the restore. The initial inventory and the catch-up
  windows include the tombstones of purged lists, concepts and variants. The
  traces keep the IDs and the parent link needed for sync. The inventory also
  allows removing an already committed purge from a cache without a
  compatible cursor.
  Migration 020 adds these guarantees and the inventory to installations that
  applied the historical version of 017, keeping their data and the list
  purges already logged. The log of concept and variant purges starts when 020
  is installed.
  Matching the starters waits for the end of the coverage and the
  confirmation of its last number. When the network comes back, the shell
  restarts the pending recovery before sending local changes.
  The network coming back during a pull is remembered and opens an attempt if
  the pull fails.
  If the remote profile is unavailable, an already signed session provides the
  local identity for seeding and opening the board. A profile received later
  enriches the session if it is still active. After an account change or a
  sign-out, an old profile response can no longer restore the previous
  identity.
  The two end-of-authentication paths share the same initial load; an
  explicit refresh keeps its own request. An older response does not replace
  the repository's last profile or a more recent write in that session.
  A successful token refresh or Auth update triggers a fresh read without
  changing the session identity; a transient refresh failure keeps the
  enriched profile and does not open that read.
  A sign-up accepted without an established session does not trigger the
  bootstrap: the form stays open and says, in FR/EN/KO, that the email must be
  confirmed.
  The RevenueCat status is invalidated at the identity transition, before the
  new profile is published. A native response grants entitlements only for the
  captured app session and the account confirmed by the SDK. Purchase/restore
  associations and operations are serialised; a callback without an account
  is a signal to read again, never proof of entitlements.
  A→B→A does not reactivate an old response. The tier granted in the current
  Supabase profile keeps its role as the source of access; `TEST_MODE` does
  not call an unconfigured purchase SDK. Store sandbox trials are still to do.
  A failed native association can be resumed on the same token by an Auth
  signal, an explicit operation or the network return already seen by the
  shell. Simultaneous calls share one attempt, with no loop and no timer. A
  signal during an operation is remembered for a coalesced read after it; the
  echoes of that read are absorbed.
- A link opened at startup can import as soon as a signed local session is
  restored, even if the remote profile is still loading.
  The repository requires an account ID before any creation or import.
  The route also captures that session and checks it again when the import
  returns, then when a deferred result behind another route is consumed.
  After a session change, it does not open the imported ID under the new
  account; it offers a recoverable way out without cancelling the copy already
  committed for the original account.
- Starter list creations share one run in progress per account and ordered
  pair. The session watches the pair as soon as it is restored, including at a
  startup from a shared link and on a change in the header. A failed import
  does not set the completion marker.
- New starter lists use the identity of the account, the pair and the
  catalogue. The top-up uses the same concept and variant IDs as the import.
  It takes into account the deletions already recorded, including for a
  language whose words were all deleted.
  Migration 023 keeps the minimal catalogue identity of new starter purges in
  the inventory, the catch-up windows and the acknowledgements. It keeps the
  origin, pair and seed ID of a list, the seed ID of a concept and the
  language of a variant. A new cache thus recognises these deletions even when
  their historical UUIDs are random.
  Old traces stay protected by UUID. For a trace already reduced to the UUID
  and the parent, the deleted catalogue keys cannot be recovered from the log.
  A remote list received without its full content waits for its concepts to
  be recovered before the catalogue top-up.
  Drafts created before the first restore stay studyable on the device. The
  queue checks their hold in the transaction that selects the progress and
  events to send. A confirmed starter identity is kept in SQLite. An offline
  change to that list or to a card does not turn it back into a draft after a
  restart.
- When the network comes back, the draft adopts the IDs of an existing starter
  list, including old random UUIDs. The transaction takes over the explicitly
  changed fields and reattaches the reviews and events to the recognised
  variants. List details and quizzes already open follow the adopted IDs.
  Additions and edits validate the active destination and resolve the old IDs
  in their transaction. An event whose references changed goes back to
  pending, and only an acknowledgement for its current fields closes its push.
  A draft with an identity conflict, or with two FSRS histories for the same
  card, stays available locally with its data and stays out of the outgoing
  queue, even if its IDs are already the same as on the server. The same
  handling protects old drafts whose initial state is unknown.

## Language pairs

JSON exports and shared links keep `langA` and `langB`, as well as the context
tags and the example of each variant. The daily path recommends only a list of
the active pair; without a matching list, it offers to prepare one.
The export reads the words through the same grouped join as the details, in a
single transaction; its historical order at equal positions is kept.
Loading a session leaves its selection playable in SQL, with a limit on each
due/new/scheduled step; it does not materialise all the IDs in an `IN` clause.
Statistics, resets and deletions per list also follow their parents in SQL,
including for large lists.
Counters and smart sessions use the list's **ordered** pair and exclude
deleted concepts/lists. An open counter re-evaluates the time at least once a
minute and stops listening when the last subscriber closes the pair's counter.
Exercises watch a deduplicated projection of the learning states and the
vocabulary; a sync acknowledgement with no learning change does not reload
their pool.
A session of due cards in both directions fills its cap from the available
direction. The main variant provides both the spoken word and its audio clip.
The other variants stay accepted.
Practice availability follows the source, the pair and the chosen direction.
The counter and the loader use the same criteria for a playable card, with an
active answer variant. The sheet deals the announced cards once each and
fills up, if needed, from the other direction or from the already scheduled
cards of the selected list. The list configurator keeps its repetitions when
it fills up a short deck.
If the last card disappears before loading, the quiz shows a recoverable
empty state.

The integration tests for recovery, push and export/import serve as
executable proofs. Validation on two devices is still needed before a beta
opening.
