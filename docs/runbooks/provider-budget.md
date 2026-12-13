# AI provider budget — beta

This procedure applies the decision of the
[STT and audio](../stt-improvement-plan.md) note: a single tester, a budget of
**EUR 20/month**, an alert at EUR 12, restriction at EUR 16 and cloud calls
stopped at EUR 20.

## Before testing

1. In each Anthropic, OpenAI and ElevenLabs dashboard, set an alert at the
   equivalent of EUR 12 and a monthly cap at EUR 20 when one is offered.
   Providers sometimes bill in USD: convert this threshold cautiously and
   keep a margin.
2. Deploy the migrations `010_provider_quota_buckets.sql`,
   `012_security_boundaries.sql` and `015_vocabulary_owner_namespace.sql`
   before the Edge Functions. An unavailable quota check stops the request to
   the provider and returns `503`.
   Between 007 and 012, the `vocab-audio` bucket stays closed to client roles.
   After 012, their read rights follow the manifest and the owner.
   Writing to the bucket stays reserved for the server role, even when a
   permissive Storage policy already exists.
   On a historical project still waiting for 012, first apply the fixed
   version of 007. Follow the [activation runbook](e2e-account.md#supabase-activation).
   The quota API can only be executed by `service_role`: the functions check
   the session with Auth, then pass the verified identity to the server. The
   thresholds are defined in SQL, never in the client.
   The audio generation lease and the new Storage rules are required before
   the new provisioning.
3. Check that no provider key is present in `.env.json`, the logs or the app.
   They stay only in the Supabase secrets.
4. Deploy the HTTP 410 tombstone of `elevenlabs-proxy` or delete that
   function from the hosted project. The current client no longer calls it;
   keeping its old deployed version would leave a way around the quotas.

## Preparing and deploying the Edge Functions

CI and deployment use Deno **2.9.6** and the same
[versioned lock](../../supabase/functions/deno.lock). The imports pin
SupabaseJS to **2.119.2** and Anthropic to **1.14.0**, and the lock pins the
versions and hashes of their transitive dependencies.
[Deno locking](https://docs.deno.com/runtime/packages/#lockfile-and-reproducible-installs).

From the root of the repository, run `python3 tool/deploy-edge-functions.py`.
The script reads the [manifest of deployable functions](../../supabase/functions/deployable-functions.json),
checks the types, runs the tests with `--frozen`, prepares the locked bundles
and starts their entry points in a test with no network access and no npm
resolution. The temporary bundles are deleted at the end.
[Deno bundling](https://docs.deno.com/runtime/reference/bundling/).

To deploy, refresh `origin/main` with `git fetch origin main`, note its full
SHA and check the validation of that commit on GitHub. Prepare the required
migrations on the target project and use the Supabase CLI (version 3.4 or
later), authenticated locally. From a clean checkout of the validated commit,
run the following command.

```bash
python3 tool/deploy-edge-functions.py --project-ref <project-ref> --commit <validated-origin-main-sha>
```

The script compares the SHA with the local `origin/main` reference, then
extracts from that commit the manifest, the sources, the lock and the startup
probe. It validates that copy and passes the manifest's self-contained bundles
to the CLI, which asks for confirmation for the named project. Checking the
review result and CI on GitHub is the operator's job.
[Supabase deployment](https://supabase.com/docs/reference/cli/supabase-functions-deploy).

The configuration passed to the CLI turns off `verify_jwt` only for
`seed-audio-publish`. A service can then authenticate with its
`sb_secret_…` key in `apikey`. The handler always checks the admin rights with
Supabase Auth before any publication.
[Edge Functions authorization headers](https://supabase.com/docs/guides/functions/auth-headers).

For a dependency update, change the exact imports, then run
`deno check --config supabase/functions/deno.json --frozen=false supabase/functions/*/index.ts`.
Review the lock diff and run the script again without a project before
committing.

## Content and audio boundaries

Edge transports that carry a key or private content refuse HTTP redirects at
the Fetch boundary, including the transports of the Supabase and Anthropic
SDKs. A 307/308 response therefore passes neither a custom key nor a body to
another origin. The tests use only fake keys.
The configured voice is resolved by own key before lease or charge; an unknown
generic language keeps the French fallback, without reading the JavaScript
prototype. Assistants limited to some languages refuse these inherited keys
before quota.

- Client assistance and transcription calls capture their session and fix
  its Authorization header before the SDK's asynchronous encoding.
  A refresh keeps the same account; a session change discards the response
  and the remaining requests. The benchmarks keep that scope before reading
  the files and over their whole batch. A request already handed to the
  transport can finish under its original identity; it does not borrow the
  credentials of the account signed in meanwhile.
- The assistants' JSON bodies are read as a stream, with a maximum of 32 KiB
  and 5 seconds. A charged word is limited to 256 characters; contexts, lists
  and rules also have bounds before any quota charge.
- The vocabulary assistant leaves out the translation topic when it is
  missing. For suggestions, it samples pairs from the same concepts in two
  grouped reads of variants. The context sent contains at most 80 pairs and
  each side fits in 256 UTF-16 units. The whole JSON envelope respects the
  32 KiB limit encoded in UTF-8.
- AI and TTS calls have a 60-second timeout with no automatic Anthropic retry.
  An exclusive 90-second SQL reservation protects each missing clip.
  Provisioning opens a shared 60-second deadline before the acquisition and
  applies it to the new cache read, the quota charge, the rendering, the
  upload to Storage and the attachment. At the deadline, the HTTP requests are
  cancelled. A timeout or an uncertain result after rendering has started
  keeps the reservation until it expires.
- Only the `NoSuchKey` object error in the Storage metadata response allows
  generation. An outage or a `404` without an object code returns `503`
  before the quota charge or the TTS call.
  [Supabase Storage error codes](https://supabase.com/docs/guides/storage/debugging/error-codes).
- For a cached clip as for a generation, the server attaches the path only to
  a still-active variant whose word and language match the clip. A concurrent
  edit or deletion returns `409` without a path. The `ready` result gives the
  path, word and language of the confirmed variant.
- Provisioning reads only the active variants of the verified account and of
  its active lists and concepts. A variant that is missing, deleted or outside
  that scope gives the same `404` answer before the cache, the quota and the
  rendering.
- User provisioning writes only under `users/<UUID>/`.
  A list's `origin` field never allows a publication under `seed/`.
  Even under `service_role`, reusing a seed requires the read RPC
  `seed_audio_is_published` of
  [028](../../supabase/migrations/028_patrol_content_readiness.sql). It joins
  the manifest and the **current** Storage object on path, id and version;
  neither a replaced object, nor an archived version, nor a deletion marker is
  enough. The publisher uses the same definition. A false result goes on to
  the private cache, then to provisioning under `users/<UUID>/`; a valid
  private clip avoids rendering. A proof error returns 503 before any charge.
  It never allows an automatic seed regeneration. Old variants already
  attached keep their fallback until the next provisioning.
  Only `seed-audio-publish`, admin only, publishes the shared catalogue.
  Send a modern `sb_secret_…` key in `apikey`, or a historical `service_role`
  JWT in `Authorization: Bearer …`. The function checks the presented key on
  the Supabase Auth admin route before any publication.
  `tool/generate_seed_audio.mjs` sends that key only to the project's
  configured HTTPS origin and refuses redirects.
  [Authentication of Supabase admin routes](https://supabase.com/kb/troubleshooting/auth-error-401-unauthorized_missing_api_key-on-admin-endpoints-ac2afd).
  Shared reads require a `published_audio_assets` entry attested by the
  identifier **and the physical version** of the Storage object. Migration
  [027](../../supabase/migrations/027_seed_audio_provenance.sql) keeps the old
  objects and manifest rows but gives them no proof.
  They stay unreadable: republishing an existing path is no longer enough to
  declare it safe. Restoring them, if ever, requires a deliberate operator
  action on approved data, with no automatic paid rendering.
  The publisher uses the same Storage presence check as user provisioning.
  An absence explicitly confirmed by `NoSuchKey` allows rendering; an outage,
  a refusal or an unqualified `404` marks the batch entry as failed, with no
  paid rendering and no manifest publication.
  The other entries of the batch can go on. An object present without a proof
  fails before any paid call. For a missing object, the publisher keeps a
  private receipt tied to the unpredictable lease before the immutable upload;
  Storage records the same receipt in the metadata of that upload. A server
  RPC matches this proof with the real object before attesting its version.
  An upload whose ACK was lost can thus be recovered, even after the lease has
  expired; an old unchecked object is never adopted.
  Migration 026 adds `acquire_seed_audio_generation`, reserved for the server
  role and the catalogue's canonical paths. It shares the atomic register of
  90-second reservations without opening the user namespace.
  After acquisition, the publisher checks Storage again before rendering.
  Its shared 60-second deadline covers reservation, re-read, rendering,
  upload and manifest. Uncertain paid work keeps its reservation until it
  expires; a concurrent call fails for that entry with no new rendering.
  After publication, a rerun counts the existing object.
- Storage checks the owner in the private path generated on the server side,
  independently of the editable `audio_path` field of a variant. The
  catalogue's published audio stays readable to authenticated users.
  On the device, access to private clips also checks the owner before looking
  at the disk or at downloads in progress. The names of the **v3** seed cache
  also rule out v2 files with a valid hash. A seed download requires an
  attested manifest version and passes it in `cacheNonce`; a server without
  027 leaves the device's TTS fallback.
  The private cache keeps its version and its owner guard. Install
  **027 before the publisher, then 028 before the fixed audio Edge function**:
  the old manifest write paths stay closed, and the new Edge function depends
  on the read RPC. An incomplete server returns 503 without rendering. Clients
  still on v2 and old CDN copies need a separate validation before release;
  this review performs no deployment and no CDN purge.
  [Atomic Storage upload metadata](https://github.com/supabase/storage/blob/master/src/storage/uploader.ts) ·
  [CDN cache behaviour](https://supabase.com/docs/guides/storage/cdn/smart-cdn).
- `review_events` limits reads, inserts, updates and deletes to the owner.
  Client roles have no truncate privilege.

## During the beta

- The two cloud STT engines share **300 requests per UTC day** and
  **80 per UTC hour**, and a single concurrent request per user.
  The server lease lasts 90 seconds. An end before the provider call or a
  provider response received in full releases the lease. A transport error or
  a timeout after sending lets the lease expire, since the provider may still
  be working. The provider call is cut on the proxy side after 60 seconds and
  the client upload is limited to 5 seconds.
- Accepted captures are mono 16 kHz PCM16 (raw ElevenLabs or WAV).
  The server checks their format and the **real 30 seconds**; a plain byte
  limit is not enough for a compressed format or another bit rate.
  The proxies accept FR/EN/KO, like the capacity announced by the Scribe
  engine. Language, audio and prompt are validated before the STT permit is
  acquired: an invalid request does not use up the shared counters and does
  not reach the provider. The ElevenLabs object check also rules out names
  inherited from the JavaScript prototype, which are not language codes.
- Both proxies limit `expected_word` to 256 characters before the quota
  charge or the provider call. The field stays optional.
- The remaining daily limits are: translation 200, suggestions 25,
  grammar 20 and audio 500. Audio provisioning uses up quota only after a
  cache miss. A request refused for concurrency or the STT cap uses up neither
  of the two STT counters.

- Note the real usage every week and keep the alerts on.
- At EUR 16, turn off the non-essential AI generators; local Whisper and the
  phone's speech recognition stay usable.
- At EUR 20, cut the provider keys or budget until the next month.
  Do not raise the cap to get around the alert: first document the decision
  in the architecture note.

## Reproducible checks

The `PR / Provider boundaries` CI checks the functions and the Auth/audio
boundaries through the Deno tests, and runs `supabase/tests/provider_quota.sql`
and the multi-account boundaries in `supabase/tests/security_boundaries.sql` on
a throwaway PostgreSQL. The SQL tests must never be run on the real database.
This check does not deploy the migrations automatically.

## Moving to several users

Review the per-user limits, the global budget and the real costs before
opening sign-ups. The current caps are deliberately suited to a single tester;
they are not a production policy.
