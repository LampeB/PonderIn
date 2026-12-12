# Ponderin V2 delivery plan: accounts and AI

*Translated from French on 12 December 2026; the original is in the git
history of this file.*

**Drawn up on 29 November 2026.** V2 adds accounts and AI to the V1 local
base. This plan prepares their return; writing it reactivates no feature. The
scope follows from the [roadmap](../release-roadmap.md) and the
[phase decision](../decisions/2026-11-28-offline-v1-and-release-phases.md).
Delivery waits for the [verified V1](2026-11-29-offline-v1.md) candidate.

## Scope and continuity with V1

The local core, the lists and FSRS progress are kept. The shape of the
no-account mode, the link to an account and the Auth outage policy are to be
specified in V2-02/V2-03 before they are implemented. The return of accounts
never justifies an implicit merge of data that belongs to several accounts.

The return of **accounts and AI is decided**. The details of the sign-in
methods and AI features are still to be framed. Sync, link sharing, TTS,
STT/Whisper and adaptive exercises are **conditional on an explicit V2 scope
choice**. The wish to keep local Whisper stands; its return date and scope are
not set. Options that are not kept stay disabled and their ticket is postponed
without blocking delivery.

V2 introduces no subscription. The technical cost limits are still needed and
independent of the future V3 offers. Social features, leaderboards and public
avatars have no planned return.

## Technical starting point

The code audited on main already has Supabase Auth, local repositories,
PushSync, checkpoints, tombstones, Edge functions and provider safeguards.
These mechanisms must be taken over behind the boundaries defined for V1;
the plan does not ask for a second sync engine or a second provider client.
The real starting point will be the base produced by the V1 PRs, to compare
with these contracts before each batch.

The established gaps remain M07 (password recovery), M21 (needless reread of
children after a rename) and M05 (incomplete link import under the cap), the
latter only before link sharing returns. **M01 is owned by V2-04 before the
entitlements and services concerned are reactivated**, with a non-regression
check in V3-03; waiting for the V3 subscriptions is not an exemption. The
[original severities](../audits/2026-11-28-release-triage.md) are not
downgraded.

## Decisions before implementation

| Topic | Decision to obtain | Owning batch |
| --- | --- | --- |
| Account | Sign-in methods, confirmation, recovery, place of the no-account mode and return links | V2-02 then V2-05 |
| Data | Local/remote matching, conflicts, data not chosen, sign-out and deletion | V2-03, V2-08 |
| Sync | Inclusion and domains actually synced; do not promise a full cloud backup without proof | V2-02 then V2-07 |
| AI | Text uses, languages, teaching criteria, data sent and refusal | V2-02, V2-11, V2-12 |
| TTS, STT/Whisper, adaptive exercises, link sharing | Included in V2 or postponed; engines/formats and criteria if included | V2-13 to V2-16 |
| Hosting and activation | Project/environment, URLs, email provider, monitoring and rollback | V2-05, V2-17 |
| Costs when opening to several users | New policy approved from the observed costs | V2-10 |

The [current AI contract](../stt-improvement-plan.md) and the
[budget runbook](../runbooks/provider-budget.md) already set **20 EUR/month**
for one tester, alert at 12 EUR, restriction at 16 EUR and stop at 20 EUR.
These thresholds are kept until a decision changes them; their configuration
and real effectiveness are still to be checked. A 20 EUR cap at each provider
does not show a global 20 EUR cap. The current per-capability limits must be
revalidated for the capabilities kept; they are neither subscription quotas
nor a production policy.

## Delivery order

| Step | Batches | Expected result |
| --- | --- | --- |
| 1. Decide and specify | V2-02, V2-03 | Features and matching model made explicit |
| 2. Secure and restore identity | V2-04, V2-05, V2-06, V2-08 | Protected server, accounts, data kept and clear lifecycle |
| 3. Add the AI kept | V2-09, V2-10, V2-12 then V2-11 | Authenticated services, controlled cost, information before upload |
| 4. Bring back the decided options | V2-07, V2-13 to V2-16 | Only the capabilities explicitly kept and verified |
| 5. Activate in a controlled environment | V2-17 | Testable configuration and shutdown |
| 6. Validate and close | V2-18, V2-19 after V1-22 | V2 candidate and proof on real flows |

The steps group results, not durations. The precise dependencies of the
tickets take precedence over the order of the table; cloud trials do not wait
for the final acceptance test to find a quota or identity problem.

## Organisation and validation

Documentation in the Obsidian vault at the root of the repository, versioned
Markdown in Git; tickets in the existing
[Notion VocabApp — Tasks](https://app.notion.com/p/f2af1e16ae5e41468d600fd8a98fa0b9)
board; code, PRs and CI in GitHub. No GitHub issue is created.

The existing V2-01 and V3-01 tickets are kept as steering tickets. Their
detailed batches are added without recreating these steering tickets or
changing the old tickets in bulk. Priority High/Medium/Low expresses the
priority of the work; severity and audit priority stay separate.

All the batches of these future phases are initially **OnHold**: this is
neither a failure nor work in progress. Framing can be prepared before the end
of the previous phase; delivery waits for its milestone. The technical
dependencies below do not require finishing a whole epic before each
sub-batch. Material decisions are still to be obtained before the batch
concerned; this plan does not implicitly decide any offer, data retention or
optional capability.

Each batch updates its contract and PROJECT_STATUS in the same commit as the
code. PRs follow the [normal protocol](../pr-validation.md): four independent
reviewers with open missions, run with Claude and with Codex (eight verdicts
per pass) before fixes, two consecutive passes with no `Bloquant` (Blocking) or
Important finding on the same head, at most 10 passes per PR under the protocol. The
catch-up exception is closed.

Proof identifies the SHA, environment, command/scenario and result. Mocks and
CI do not prove physical, SMTP or Store flows. Preparing the services
authorises neither publication nor real payment. The distribution checks of
the [distribution runbook](../runbooks/whisper-gpl-distribution.md) apply
before any external distribution of the deliverable concerned.

## Steering and tickets

The [V2-01 steering ticket](https://app.notion.com/4277700fd0fb81a8919ae4308c982718) is reused.
**18 sub-batches created in Notion**, that is 19 tickets with this steering
ticket, all on hold at this stage. Criteria and dependencies were checked
after saving. No application batch is declared delivered.

| Batch | Work priority | Technical prerequisites | Special condition |
| --- | --- | --- | --- |
| [V2-02 — Decide the minimal scope of V2 accounts and AI](https://app.notion.com/p/4277700fd0fb8192bc6edf80c096ccd7?pvs=204) | High | No technical batch | — |
| [V2-03 — Specify the link of the local profile and data conflicts](https://app.notion.com/p/4277700fd0fb813a9581d881ce709f9f?pvs=204) | High | V2-02, V1-02, V1-03 | — |
| [V2-04 — Close M01 and prepare the private server base](https://app.notion.com/p/4277700fd0fb8185ba28c58773fb49bc?pvs=204) | High | V2-02 | — |
| [V2-05 — Restore accounts and finish password recovery](https://app.notion.com/p/4277700fd0fb8100971bfc1a137e4294?pvs=204) | High | V2-02, V2-04 | — |
| [V2-06 — Implement the link of V1 data to the chosen account](https://app.notion.com/p/4277700fd0fb818789fac3c6b725eeeb?pvs=204) | High | V2-03, V2-04, V2-05 | — |
| [V2-07 — Bring back sync if its V2 scope is kept](https://app.notion.com/p/4277700fd0fb81cda388eaf41b7b1752?pvs=204) | High | V2-03, V2-04, V2-06 | Explicit inclusion, otherwise postponed |
| [V2-08 — Define then implement sign-out and the data lifecycle](https://app.notion.com/p/4277700fd0fb81448a3fc55bd3010c19?pvs=204) | High | V2-03, V2-05, V2-06 | — |
| [V2-09 — Connect the AI kept to an authenticated server boundary](https://app.notion.com/p/4277700fd0fb81e59d59faa60eea0ef0?pvs=204) | High | V2-02, V2-04 | — |
| [V2-10 — Reactivate the technical limits and control the single-tester cost](https://app.notion.com/p/4277700fd0fb81dbbbf6fbe590717169?pvs=204) | High | V2-02, V2-09 | — |
| [V2-11 — Deliver the selected text AI features](https://app.notion.com/p/4277700fd0fb810c9777ebf632b945e0?pvs=204) | High | V2-09, V2-10, V2-12 | — |
| [V2-12 — Prepare the information on data and cloud traces](https://app.notion.com/p/4277700fd0fb8182891cef18adab0637?pvs=204) | High | V2-02, V2-09 | — |
| [V2-13 — Frame and bring back TTS only if it is kept](https://app.notion.com/p/4277700fd0fb819ab6d5ec02998468ad?pvs=204) | Medium | V2-02, V2-09, V2-10, V2-12 | Explicit inclusion, otherwise postponed |
| [V2-14 — Frame and bring back STT and local Whisper without a GPL wrapper](https://app.notion.com/p/4277700fd0fb818eb539d31f138ed2c2?pvs=204) | Medium | V2-02, V2-09, V2-10, V2-12 | Explicit inclusion, otherwise postponed |
| [V2-15 — Decide then bring back any adaptive exercises](https://app.notion.com/p/4277700fd0fb81cfbe5af86e80841688?pvs=204) | Medium | V2-02, V2-06 | Conditional dependencies: V2-09, V2-10, V2-12 |
| [V2-16 — Make link sharing reliable if it returns in V2](https://app.notion.com/p/4277700fd0fb81739481d9973fc53b81?pvs=204) | Medium | V2-02, V2-06, V2-07 | Explicit inclusion, otherwise postponed |
| [V2-17 — Prepare the controlled activation and rollback of the services](https://app.notion.com/p/4277700fd0fb818b9681e5af4cbacb90?pvs=204) | High | V2-04, V2-05, V2-09, V2-10, V2-12 | — |
| [V2-18 — Validate V1 to V2 and the account-cloud boundaries](https://app.notion.com/p/4277700fd0fb81429468e2bbf4db427a?pvs=204) | High | V2-06, V2-08, V2-11, V2-17 | Conditional dependencies: V2-07, V2-13, V2-14, V2-15, V2-16 |
| [V2-19 — Run acceptance and close the V2 preparation](https://app.notion.com/p/4277700fd0fb81c792f6c8a512108187?pvs=204) | High | V1-22, V2-18 | — |

### V2-02 Decide the minimal scope of V2 accounts and AI

**Type:** Decision. **Notion category:** Design. **Work priority:** High.

**Prerequisites:** no technical batch.

Obtain the needed product decisions without reactivating the whole historical scope.

- [ ] Choose the sign-in methods actually delivered, the confirmation/recovery flow and the place of the no-account mode; the local core stays the base.
- [ ] Decide whether sync is part of V2 and which data it covers: vocabulary, FSRS, events, study days, history and settings.
- [ ] Choose the useful text AI features, their languages, the data sent and the teaching acceptance criteria.
- [ ] Explicitly classify TTS, STT/Whisper, adaptive exercises and link sharing: included in V2 with a precise scope, or postponed; social stays unplanned.
- [ ] Settle the choices on data linking, sign-out/deletion and information/consent before cloud; prepare options before asking for the decision.
- [ ] Keep V2 without subscriptions; state the Android target and any iOS extension without promising it.

**Validation:** Decision matrix linked to the roadmap and the contracts concerned; no option is included by default.

### V2-03 Specify the link of the local profile and data conflicts

**Type:** Architecture and decision. **Notion category:** Backend & Sync. **Work priority:** High.

**Prerequisites:** V2-02, V1-02, V1-03.

Define the move from V1 local progress to an account with no loss and no implicit merge.

- [ ] Describe a new account, an account that already has data, several local profiles and an account switch; have the visible matching rule chosen.
- [ ] Define identities, key mappings, seed_id, ownership of variants and handling of data not chosen.
- [ ] If sync is kept, specify conflicts for FSRS, events, deletions and clocks; reuse the existing durable protocol rather than a second engine.
- [ ] Specify transactions, idempotency, interrupted migration, recovery and rollback; do not arbitrarily convert old calendar days.
- [ ] Define the availability of the local core during an Auth outage and the scope of resets/export/deletion.

**Validation:** Review of the contract against the SQLite/PostgreSQL schemas and multi-owner scenarios; product choices recorded before a real migration.

### V2-04 Close M01 and prepare the private server base

**Type:** Security and migrations. **Notion category:** Backend & Sync. **Work priority:** High.

**Prerequisites:** V2-02. **Findings kept:** M01 (Important / P1).

Secure profiles, roles and services before reactivating accounts or billable capabilities.

- [ ] Forbid client roles from INSERT/UPDATE on subscription fields and any other server entitlement field; also test the old permissive policies.
- [ ] Keep a legitimate admin grant path, limited and verifiable, without a privileged key in the app.
- [ ] Check RLS, SECURITY DEFINER functions, Storage, JWT, permissions and multi-account boundaries for the kept capabilities only.
- [ ] Define migrations/client compatibility and validation on a throwaway database before the hosted project; do not assume the real state of the dashboards.
- [ ] V3 reuses this single M01 fix; securing V2 does not wait for the subscriptions work.

**Validation:** Real PostgreSQL migrations, SQL ACL/RLS tests with the anon/authenticated/service_role roles, self-grant attempts by INSERT and UPDATE, and multi-account operations.

M01 keeps the audit's Important/P1. Its fix has this single owner; V3-03 checks its non-regression.

### V2-05 Restore accounts and finish password recovery

**Type:** Implementation and fix. **Notion category:** UI. **Work priority:** High.

**Prerequisites:** V2-02, V2-04. **Findings kept:** M07 (Important / P1).

Deliver the chosen account flows with full recovery and understandable errors.

- [ ] Sign-up/confirmation/sign-in work with the decided methods; do not present unconfigured OAuth as available.
- [ ] The recovery link leads to entering and actually updating the new password; handle an expired link, an already used link and cancellation.
- [ ] Define and check return URLs/deep links, cold start and an already open app; no domain is assumed to be owned.
- [ ] A profile or refresh failure does not restore the identity of an old session; A→B→A is covered.
- [ ] Localise the errors and keep local data when a sign-in fails.

**Validation:** Repository/route and session tests, then a real SMTP/deep link scenario in a test environment; a mock does not prove that the email arrived.

Reuse the historical ticket Clean login error handling for the items that still apply; do not close that old ticket without proof.

**Linked historical tickets:** [Sign-in errors](https://app.notion.com/3967700fd0fb818e962cc1a9313a1e91). This plan does not change their status.

### V2-06 Implement the link of V1 data to the chosen account

**Type:** Migration. **Notion category:** Backend & Sync. **Work priority:** High.

**Prerequisites:** V2-03, V2-04, V2-05.

Apply the linking contract without silently changing the owner of the data.

- [ ] Present the local and remote data to match according to the decision; no implicit account merge.
- [ ] Keep the included lists, relations, FSRS progress, events and history, with their stable identities and mappings.
- [ ] Make the operation atomic/replayable and recoverable after a failure, a close or a second attempt.
- [ ] An account switch during the operation neither sends nor adopts data under the wrong account.
- [ ] Validate on a recoverable copy before any migration of the real data set.

**Validation:** Real SQLite plus throwaway PostgreSQL: new/filled account, colliding IDs, interruption, resumption, double linking and A/B/A switch.

### V2-07 Bring back sync if its V2 scope is kept

**Type:** Conditional option and fix. **Notion category:** Backend & Sync. **Work priority:** High.

**Prerequisites:** V2-03, V2-04, V2-06. **Findings kept:** M21 (Suggestion / P3).

Connect the chosen synced capabilities to the existing durable engine, without degrading local reads.

- [ ] Before development, explicit decision on the synced data and the conflict policy; otherwise mark the batch as postponed.
- [ ] Keep the durable queue, conditional acknowledgements, tombstones, pagination, checkpoints and owner/session isolation of the current protocol.
- [ ] Cover the domains actually kept; do not announce synced history/settings if only words are synced.
- [ ] Fix M21: a metadata rename does not reload every child without need.
- [ ] Failures and network recovery do not block the local core; an account switch does not replay operations under another identity.

**Validation:** Queue/pull tests on real SQLite/PostgreSQL and two-device scenarios for conflicts, deletion, sign-out, intermittent network and resumption after a restart.

Sync does not follow from the return of accounts alone; it stays conditional on V2-02.

**Linked historical tickets:** [Historical sync queue](https://app.notion.com/3927700fd0fb8184ae5bec55b675bf50). This plan does not change their status.

### V2-08 Define then implement sign-out and the data lifecycle

**Type:** Data and experience. **Notion category:** Backend & Sync. **Work priority:** High.

**Prerequisites:** V2-03, V2-05, V2-06.

Make explicit what happens to local/remote data on sign-out, account switch or account deletion.

- [ ] Have local retention, any return without an account and the scope of export/deletion approved before destructive operations.
- [ ] Cancel transports and late responses; no data from account A shown or sent under B.
- [ ] Separate sign-out, local wipe and remote deletion; contextual confirmation for a real deletion.
- [ ] Define the handling of pending writes and the effect on any restore; do not resurrect deleted data.
- [ ] Document the export capabilities actually available without presenting the vocabulary export as a full backup.

**Validation:** Multi-account and interruption tests on throwaway databases; real remote deletion only on dedicated test accounts.

### V2-09 Connect the AI kept to an authenticated server boundary

**Type:** Architecture and implementation. **Notion category:** Backend & Sync. **Work priority:** High.

**Prerequisites:** V2-02, V2-04.

Reuse the existing Edge Functions and boundaries for the chosen AI features, without exposing secrets.

- [ ] Inventory the endpoints kept and leave the excluded old proxies/functions disabled; no global deployment of the manifest by default.
- [ ] Validate real identity, size/body/languages, timeouts and permissions before any billable call.
- [ ] Provider keys stay on the server; refuse redirects that carry keys or private bodies.
- [ ] Capture the session before asynchronous operations; a late response is adopted only by the session that owns it.
- [ ] Plan for errors, cancellation and no network without bringing back a server lock on local study.

**Validation:** Deno/transport and security tests with fake keys; session and late-response tests; no billable request needed for these tests.

### V2-10 Reactivate the technical limits and control the single-tester cost

**Type:** Operations and cost. **Notion category:** Backend & Sync. **Work priority:** High.

**Prerequisites:** V2-02, V2-09.

Make the already decided safeguards operational before any cloud use.

- [ ] Keep the existing reference: 20 EUR/month, alert at 12 EUR, restriction at 16 EUR, stop at 20 EUR; any change requires a documented decision.
- [ ] Check that this budget applies across all providers: several 20 EUR provider caps do not prove a global 20 EUR cap.
- [ ] Revalidate the per-user and per-capability limits only for the capabilities kept; distinguish these technical bounds from the V3 commercial quotas.
- [ ] Check the real cost, reservations/cache, concurrency and no double billing on retry; an unavailable quota forbids the call.
- [ ] Define measurement, alert, restriction and shutdown that can actually be checked; state the measurement delay and the margin, without claiming a hard cap that is not guaranteed.
- [ ] Have the global budget and limits reviewed before opening to several users, rather than reusing a single-tester policy in production.

**Validation:** SQL/Deno for reservations and concurrency, threshold/shutdown simulation and proof of the dashboard configuration; reconcile the measures with provider usage.

The 20 EUR is an earlier decision of the runbook, not a subscription price nor a new per-provider allowance.

### V2-11 Deliver the selected text AI features

**Type:** Implementation. **Notion category:** Quiz. **Work priority:** High.

**Prerequisites:** V2-09, V2-10, V2-12.

Bring back the AI uses kept, with validated outputs and understandable recovery.

- [ ] Implement only translations/suggestions or other uses explicitly chosen in V2-02, without reactivating the adaptive generator by default.
- [ ] Validate the schema, language, length and useful content of responses before any insertion; a provider response is untrusted data.
- [ ] The user controls the adoption of suggestions and partial errors; keep the local validations and the seed_id values.
- [ ] Check teaching quality on the targeted pairs and errors/cancellation/quota/network; keep local study working without AI.
- [ ] Avoid replacing the reviewed catalogue with unverified runtime content or adding languages without framing.

**Validation:** Deterministic tests on valid/invalid outputs and adoption flows; targeted evaluation with real calls bounded by the budget after authorised activation.

### V2-12 Prepare the information on data and cloud traces

**Type:** Decision and implementation. **Notion category:** Design. **Work priority:** High.

**Prerequisites:** V2-02, V2-09.

Define the data sent and inform the user before the first upload.

- [ ] Document data, providers, purpose, retention and traces for each activated capability; check the applicable terms at implementation time.
- [ ] Have the information/consent choices and refusal settled; no audio sent by surprise if voice returns.
- [ ] Minimise contexts and logs; exclude secrets, WAV/transcripts and raw personal data from delivery logs by default.
- [ ] Plan for deletion and diagnostics without a public corpus; keep the lab safeguards limited to authorised builds.
- [ ] Localise the texts and link the policy to what is actually deployed, without inventing a retention period.

**Validation:** Tests of the flows before the first upload/refusal, payload/log inspection and review of provider settings; separate legal check if distribution is considered.

### V2-13 Frame and bring back TTS only if it is kept

**Type:** Conditional option. **Notion category:** Audio & STT. **Work priority:** Medium.

**Prerequisites:** V2-02, V2-09, V2-10, V2-12. **Findings kept:** H02 (Historical limit / P2).

Prepare then deliver the chosen TTS without reactivating the whole old audio chain.

- [ ] Before implementation, state the local/cloud engines, languages, offline availability, cache and latency criteria; otherwise postpone explicitly.
- [ ] Use AudioDirector and the native stop contracts, with no ad hoc audio calls in the screens.
- [ ] Provision/reuse clips according to the chosen contract; no repeated cloud generation for each card.
- [ ] Handle or explicitly keep the H02 limit of an optional clip with a late error, according to the scope kept.
- [ ] Check content boundaries, Storage, session and the notices of the reintroduced dependencies only.

**Validation:** Orchestration/native channel tests and physical output/stop/interruption trials; quality and latency measured on the languages kept.

### V2-14 Frame and bring back STT and local Whisper without a GPL wrapper

**Type:** Conditional option. **Notion category:** Audio & STT. **Work priority:** Medium.

**Prerequisites:** V2-02, V2-09, V2-10, V2-12.

Keep the local Whisper option and bring back recognition only in an explicitly chosen batch.

- [ ] Have the place of STT in V2, engines, models/languages, size, fallback and measurable thresholds decided; the wish to keep Whisper does not set its return date.
- [ ] Reuse VoiceTurnMachine/SttRace and the clean MIT bridge to whisper.cpp; never bring back whisper_flutter_new.
- [ ] Check the microphone permission, download of a pinned model with checksum, cancellation and cleanup after inference.
- [ ] Inform before any cloud audio upload and respect session, quota and stopping the upload after a local success, according to the contract kept.
- [ ] Keep corpus/diagnostics private and locked; do not announce local Whisper on iOS before a dedicated bridge and physical tests.

**Validation:** License check, machine/native channel and model tests, then accuracy/latency/resources on a device; no proof by mock alone.

The historical ticket STT engine routing stays the context for routing; its premium notions do not set the V3 offers.

**Linked historical tickets:** [Historical STT routing](https://app.notion.com/3967700fd0fb8166a050da2eb2844622). This plan does not change their status.

### V2-15 Decide then bring back any adaptive exercises

**Type:** Conditional option. **Notion category:** Quiz. **Work priority:** Medium.

**Prerequisites:** V2-02, V2-06. **Conditional prerequisites:** V2-09, V2-10, V2-12 depending on the capabilities kept.

Isolate any return of adaptive exercises from the FSRS spaced repetition already kept.

- [ ] Decide whether this capability returns in V2 or later, which formats, which languages and which data guide the adaptation.
- [ ] Formalise teaching goals, progression/distractor rules and correctness criteria; the historical drills ticket is not enough to revalidate the scope.
- [ ] Distinguish AI generation, authored bank, local adaptation and FSRS scheduling in the contracts.
- [ ] Validate the exercises before showing them, plan errors/cache/fallback according to the decision and avoid invalid automatic writes.
- [ ] Keep a usable local study flow and check the prerequisites on the content actually shipped.

**Validation:** Tests of the rules/vectors, teaching validation of the examples and failure flows; seed-content skill if the catalogue changes.

If no adaptive exercise is kept in V2, postpone the ticket without blocking the release. Any generation or adaptation that calls a provider also waits for V2-09/V2-10/V2-12; local templates need no new AI call.

**Linked historical tickets:** [Historical drills](https://app.notion.com/3b67700fd0fb81f69b38d42f9edbdf40); [Historical multimodal progression](https://app.notion.com/39d7700fd0fb81409a1fe9d1248c9b90). This plan does not change their status.

### V2-16 Make link sharing reliable if it returns in V2

**Type:** Conditional option and fix. **Notion category:** Backend & Sync. **Work priority:** Medium.

**Prerequisites:** V2-02, V2-06, V2-07. **Findings kept:** M05 (Important / P1).

Close the risk of an incomplete import before any return of online sharing.

- [ ] Obtain an explicit decision on the return and on visibility; otherwise keep this capability disabled.
- [ ] Really paginate lists/concepts/variants instead of assuming an exhaustive nested read under the PostgREST cap.
- [ ] Check completeness before announcing success and allow resumption/deduplication after a historically truncated import.
- [ ] Keep ownership, import provenance, local edits and the session guard during native sharing.
- [ ] Validate the public content boundaries without opening social/leaderboard/avatars.

**Validation:** Cases with more than 1,000 rows and an explicit cap, real SQLite, failure/resumption and account switch; check the hosted project configuration separately.

M05 is Important/P1; the real hosted cap was not checked by the audit. This ticket depends on a kept sync or on a targeted upload contract explicitly added to V2-03.

### V2-17 Prepare the controlled activation and rollback of the services

**Type:** Operations. **Notion category:** Testing. **Work priority:** High.

**Prerequisites:** V2-04, V2-05, V2-09, V2-10, V2-12.

Make the online environment observable and recoverable before real activation.

- [ ] Identify the target environment/project, the migrations and the functions actually needed; separate test and real data.
- [ ] Check keys, URLs/Auth/SMTP, flags, old functions/proxies and provider limits; do not assume that a green CI configures them.
- [ ] Define minimal metrics without private content, alerts and an AI shutdown procedure; keep the local core available.
- [ ] Prepare backup/migration/rollback compatible with the data, with no destructive command on the real project during preparation.
- [ ] Activation or publication does not follow from this planning ticket; follow the authorisations of the actual batch and the runbook on a validated SHA.

**Validation:** Exercise in a test environment: provider outage, quota unavailable, missing keys, cloud shutdown and resumption; configuration log without secrets.

### V2-18 Validate V1 to V2 and the account-cloud boundaries

**Type:** Tests and validation. **Notion category:** Testing. **Work priority:** High.

**Prerequisites:** V2-06, V2-08, V2-11, V2-17. **Conditional prerequisites:** V2-07, V2-13, V2-14, V2-15, V2-16 depending on the capabilities kept.

Consolidate the integration proof without turning the online return into a regression of the local base.

- [ ] CI with host tests, SQL migrations, Edge/transport and real builds; isolated test data sets and no secrets in Git.
- [ ] Cover the V1→V2 link, new/filled account, M07 recovery, forbidden cross-account access and M01 non-regression.
- [ ] Check A/B/A sessions, late requests, intermittent network, restart and resumption of writes within the kept scope.
- [ ] Test on two devices if sync is included; physically test only the TTS/STT capabilities kept.
- [ ] Check AI quality/cost and the absence of private data in traces; no SMTP/Store/device scenario that was not run is declared passed.

**Validation:** Matrix linked to the SHA and environments; run the optional batches only if they are included.

### V2-19 Run acceptance and close the V2 preparation

**Type:** Milestone. **Notion category:** Testing. **Work priority:** High.

**Prerequisites:** V1-22, V2-18.

Gather a verified V2 candidate and documentation that clearly separates the capabilities that actually came back.

- [ ] Mandatory batches finished; each V2-07/V2-13 to V2-16 option explicitly included and validated, or postponed with a decision.
- [ ] Physical Android acceptance test: V1 data kept, accounts/AI, cloud errors and local core; other platforms only if validated.
- [ ] Budget/configuration and security checks actually verified; no subscription activated to complete V2.
- [ ] Update PROJECT_STATUS, roadmap, contracts, tests and guides in the same commits as the batches; final consistency check.
- [ ] CI and four targeted reviews converged on the final head, artefact/notices and rollback procedure linked.
- [ ] Any distribution needs its own license/privacy checks and authorisation; no automatic publication.

**Validation:** Checklist linked to the PRs/SHAs, artefact, decisions and proof; apply the normal protocol with at most 10 passes per PR.

## Active sources

- [What is actually delivered](../../PROJECT_STATUS.md) and [roadmap](../release-roadmap.md).
- [V1 plan](2026-11-29-offline-v1.md) and [audit triage](../audits/2026-11-28-release-triage.md).
- [Sync and sessions](../synchronization.md).
- [Audio/AI architecture and limits](../stt-improvement-plan.md).
- [Provider budget](../runbooks/provider-budget.md), [E2E environment](../runbooks/e2e-account.md).
- [License boundary and distribution](../runbooks/whisper-gpl-distribution.md).
