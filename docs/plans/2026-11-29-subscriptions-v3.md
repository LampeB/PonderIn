# PonderIn V3 delivery plan: subscriptions

*Translated from French on 12 December 2026; the original is in the git
history of this file.*

**Drawn up on 29 November 2026.** V3 adds subscription tiers to V2; delivery
waits for a [verified V2 candidate](2026-11-29-accounts-ai-v2.md). This plan
activates no offer and no payment. The [roadmap](../release-roadmap.md) and
the [phase decision](../decisions/2026-11-28-offline-v1-and-release-phases.md)
set the order of the releases. Product V3 does not mean the design direction
that is also named V3.

## Scope and commercial decisions

The return of subscriptions is decided; **names, tiers, prices, currencies,
billing periods and caps are still to be decided**. The current
free/student/premium values and the old pack tickets are not a decision on
the future offers. Student offers, trials, promotions, packs and additional
channels are included only if they are explicitly kept.

V1/V2 vocabulary and progress are kept. What happens to data above a new
quota and offline access after expiry must be defined before a restriction is
applied. No downgrade justifies an implicit deletion. Adding payment does not
bring social features into V3.

## Starting point and trust boundaries

PurchaseService, its native channel tests and the subscription offer screen
existed until 19 December 2026, with SDK binding to the session and
serialised operations. V1-05 removed them from the code with the RevenueCat
SDK ([native boundary](../decisions/2026-12-19-v1-native-boundary.md)). V3-04
restores them from the Git history (the commit before PR 150) once the V3
prerequisites are met, then fixes the confirmed gaps, rather than writing a
second Store access.

M06 is about resuming CustomerInfo after a failure; M08 about bypassing
quotas through import. M01 is about server entitlements that users can grant
themselves: its **single fix belongs to V2-04**, before any use, and V3-03
checks its non-regression. No paywall screen or local premium state replaces
a server authorisation for a protected operation. See the
[audit triage](../audits/2026-11-28-release-triage.md).

The Store/RevenueCat→server→client confirmation chain must be specified:
sources, priority of admin grants, cache version/expiry, events and
reconciliation. The details are decided in V3-03; the plan does not silently
choose a grace or purchase transfer policy.

## Decisions before implementation

| Topic | Decision to obtain | Owning batch |
| --- | --- | --- |
| Offers | Names, prices, periods, currencies, features, caps and any trials/promotions | V3-02 |
| Entitlements | Authorised source, priority of grants, unknown state, expiry/cache and offline behaviour | V3-02, V3-03 |
| Data after a restriction | Viewing/editing data above the quota with no silent loss | V3-02 then V3-06/V3-09 |
| Store/app account | Restore rule, linking and any transfer between accounts | V3-11 |
| Platforms | Stores actually targeted, developer accounts, IDs and test environment | V3-02, V3-08 |
| Cost when opening commercially | Observed costs, limits and global budget approved | V3-10 |
| Distribution | License of the own code still open, notices, data and terms that actually apply | V3-14, before distribution |

Platform requirements and provider terms will have to be checked against
their official sources at the time of the batch; this plan does not present an
old Store behaviour as a current rule. The
[20 EUR of the single-tester budget](../runbooks/provider-budget.md) are
neither a price nor a production budget adopted automatically.

## Delivery order

| Step | Batches | Expected result |
| --- | --- | --- |
| 1. Decide and define entitlements | V3-02, V3-03 | Offer matrix and chain of trust |
| 2. Prepare configuration and identity | V3-08, V3-11 | Sandbox products and app/Store linking |
| 3. Connect client and server | V3-04, V3-05 | Verified purchases/restores and events |
| 4. Apply rules and transitions | V3-06, V3-07, V3-09, V3-10 | Uniform quotas, UX, tier change and controlled cost |
| 5. Verify | V3-12 then V3-13 | CI and physical sandbox acceptance test |
| 6. Close after V2 | V3-14 after V2-19 | Documented candidate and verified commercial preparation |

Framing and rule tests can be prepared before the V2 release; commercial
activation waits for the candidate's proof and the authorised actions. No
production subscription is created or bought here.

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
code. PRs follow the [normal protocol](../pr-validation.md): the independent
reviewers it requires for the PR, with open missions, all their verdicts
collected before fixes, two consecutive passes with no `Blocker` or
Important finding on the same head, at most 10 passes per PR under the protocol. The
catch-up exception is closed.

Proof identifies the SHA, environment, command/scenario and result. Mocks and
CI do not prove physical, SMTP or Store flows. Preparing the services
authorises neither publication nor real payment. The distribution checks of
the [distribution runbook](../runbooks/whisper-gpl-distribution.md) apply
before any external distribution of the deliverable concerned.

## Steering and tickets

The [V3-01 steering ticket](https://app.notion.com/4277700fd0fb810ebb82efeb0e607aa3) is reused.
**13 sub-batches created in Notion**, that is 14 tickets with this steering
ticket, all on hold at this stage. Criteria and dependencies were checked
after saving. No application batch is declared delivered.

| Batch | Work priority | Technical prerequisites | Special condition |
| --- | --- | --- | --- |
| [V3-02 — Decide the subscription offers and rules](https://app.notion.com/p/4277700fd0fb81b79f89f64920bde00e?pvs=204) | High | No technical batch | — |
| [V3-03 — Specify the source of truth for entitlements and server grants](https://app.notion.com/p/4277700fd0fb819fbf06fd5efdf7f7c6?pvs=204) | High | V3-02, V2-04 | — |
| [V3-04 — Make RevenueCat linking and entitlement resumption reliable](https://app.notion.com/p/4277700fd0fb8143b545fab6bd1f6acd?pvs=204) | High | V3-03, V3-11 | — |
| [V3-05 — Connect the server confirmation of purchases and revocations](https://app.notion.com/p/4277700fd0fb81fdba9ce913b1c7d672?pvs=204) | High | V3-03 | — |
| [V3-06 — Enforce the commercial quotas on every path](https://app.notion.com/p/4277700fd0fb818da0fce53ca134dbe6?pvs=204) | High | V3-02, V3-03, V3-05 | — |
| [V3-07 — Build the offer screens and handle purchase states](https://app.notion.com/p/4277700fd0fb8112b9fbfbef5b2a3a7d?pvs=204) | High | V3-02, V3-04 | — |
| [V3-08 — Prepare Store products and test environments](https://app.notion.com/p/4277700fd0fb8108b9d3dfc866e68634?pvs=204) | High | V3-02, V3-03 | — |
| [V3-09 — Handle tier changes and end of entitlements without loss](https://app.notion.com/p/4277700fd0fb81788e21f468ad8878fb?pvs=204) | High | V3-04, V3-05, V3-06 | — |
| [V3-10 — Connect offers, AI usage and the operating budget](https://app.notion.com/p/4277700fd0fb81f6b4dff7674aba6e1c?pvs=204) | High | V2-10, V3-03, V3-06 | — |
| [V3-11 — Secure the link between the app account and the purchase account](https://app.notion.com/p/4277700fd0fb813e910ad2a120997559?pvs=204) | High | V2-06, V3-03 | — |
| [V3-12 — Cover entitlements and purchases in CI](https://app.notion.com/p/4277700fd0fb81eb9527fc400357ce84?pvs=204) | High | V3-04, V3-05, V3-06, V3-07, V3-09, V3-10 | — |
| [V3-13 — Run acceptance tests of purchases and restores in sandbox on a device](https://app.notion.com/p/4277700fd0fb816a8dc6d7843e3750b5?pvs=204) | High | V3-08, V3-12 | — |
| [V3-14 — Close the commercial and documentation preparation of V3](https://app.notion.com/p/4277700fd0fb81dbad96c6fc2686aea9?pvs=204) | High | V2-19, V3-13 | — |

### V3-02 Decide the subscription offers and rules

**Type:** Decision. **Notion category:** Design. **Work priority:** High.

**Prerequisites:** no technical batch.

Define the subscription tiers without turning the old values in the code into a commercial decision.

- [ ] Have names/tiers, prices/currencies/billing periods, included features and quotas decided; the current free/student/premium values are a historical state.
- [ ] Decide what happens to data already created after a downgrade, expiry, refund or overrun; no implicit deletion.
- [ ] Define offline access, unknown entitlement state, grace, cancellation, and trials/promotions and student offers only if kept.
- [ ] Decide the platforms/sales channels and the relation between the app account and the Store account; do not assume an existing domain or merchant account.
- [ ] Keep the technical cost limits independent of the offers and bring back no commercial cap in the V1 artefact.

**Validation:** Offer×capability×state matrix with concrete cases and user decisions recorded before the Store configuration.

**Linked historical tickets:** [Historical paid packs, not decided for V3](https://app.notion.com/3937700fd0fb8178840cd217d3faed6e). This plan does not change their status.

### V3-03 Specify the source of truth for entitlements and server grants

**Type:** Architecture and security. **Notion category:** Backend & Sync. **Work priority:** High.

**Prerequisites:** V3-02, V2-04. **Findings kept:** M01 (Important / P1).

Base paid entitlements on a defined chain of trust rather than on a boolean the client can edit.

- [ ] Reuse the M01 fix from V2-04 and check its non-regression before any entitlement read.
- [ ] Define the authorised Store/RevenueCat sources and any admin grants, their priority, duration and revocation.
- [ ] Define active/expired/unknown/pending states according to the decisions; cache, version and offline duration are explicit.
- [ ] Costly and protected APIs check the relevant entitlements on the server, independently of what the client shows.
- [ ] Document the identity contract, events, minimal audit trail and migration of the old fields; no legitimate grant removed without a rule.

**Validation:** ACL/RLS tests and an entitlement matrix on real test data; check migrations/upgrades, not only Dart models.

This batch does not recode M01: the fix is owned by V2-04 even if the commercial opening waits for V3.

### V3-04 Make RevenueCat linking and entitlement resumption reliable

**Type:** Fix and implementation. **Notion category:** Monetization. **Work priority:** High.

**Prerequisites:** V3-03, V3-11. **Findings kept:** M06 (Important / P1).

Make purchase, restore and refresh consistent with the session and network errors.

- [ ] Fix M06: a failed CustomerInfo reread is retried in the same session after the network returns or an action, with no loop and no persistent stale entitlements.
- [ ] Keep the distinct signals received during an operation/reread and absorb only true echoes.
- [ ] Serialise linking/purchase/restore; check the SDK account and the session token before publishing.
- [ ] Handle unknown states according to V3-02/V3-03; do not turn a read failure into proof of an active entitlement.
- [ ] Restore the removed service and its native channel tests from the Git history (V1-05 removed them), with `purchases_flutter` and the billing permission, turn `AppConfig.subscriptionsEnabled` on (upgrade actions, `/paywall` and free-plan caps), and update `tool/check-v1-native-surface.py`, which refuses that permission; do not create a second competing source of entitlements.

**Validation:** Real simulated SDK channels: distinct callbacks, failure/success, network, A/B/A, late return and resumption; sandbox confirms the native integration.

### V3-05 Connect the server confirmation of purchases and revocations

**Type:** Server implementation. **Notion category:** Backend & Sync. **Work priority:** High.

**Prerequisites:** V3-03.

Apply entitlement changes from a verified and replayable provider source.

- [ ] Choose the confirmation adapter according to V3-03, reusing the provided validation services rather than needlessly reimplementing the Stores.
- [ ] Check the authentication/signature/origin of events according to the chosen mechanism; no arbitrary client event grants access.
- [ ] Handle idempotency, duplicate/out-of-order events, delays, renewal, expiry and revocation.
- [ ] Define reconciliation after a missed event, and monitoring without private receipts/tokens in the logs.
- [ ] Link the event to the right account with the V3-11 rule; sandbox environment separate from production.

**Validation:** Server tests with fake authorised/refused events, replay/order/loss and outage; end-to-end sandbox trials before commercial activation.

### V3-06 Enforce the commercial quotas on every path

**Type:** Fix and implementation. **Notion category:** Backend & Sync. **Work priority:** High.

**Prerequisites:** V3-02, V3-03, V3-05. **Findings kept:** M08 (Important / P1).

Close the quota bypasses without altering the data already acquired.

- [ ] One quota decision covers creation, file import, link import if available, AI suggestions and the other kept paths.
- [ ] Check remote limits atomically under concurrency; client restrictions serve the UX, they are not a security boundary.
- [ ] Handle M08 with tests of an import that bypasses the quota and of origin=user/starter/import coexisting.
- [ ] Define offline behaviour and reconciliation after an overrun according to V3-02; no list or progress wiped arbitrarily.
- [ ] Distinguish offer quotas from validation bounds and from the global provider budget; a missing entitlement opens no bypass.

**Validation:** Repository/SQLite and concurrent server tests: threshold-1/threshold/threshold+1, multi-path imports, resumption/cancellation and tier change.

### V3-07 Build the offer screens and handle purchase states

**Type:** Experience and implementation. **Notion category:** UI. **Work priority:** High.

**Prerequisites:** V3-02, V3-04.

Present the offers actually available and the purchase results without false promises.

- [ ] Use the price/currency/billing period of the real Store offers; no invented price and no unavailable offer shown as purchasable.
- [ ] Handle pending, cancelled, failed, active, expired/unknown purchases and restore according to the decided matrix.
- [ ] Plan subscription management, return from the purchase page and continuity of local data.
- [ ] Localise the labels, accessibility, themes and large fonts; clearly explain technical quota versus commercial offer.
- [ ] Do not add paid packs or a student offer because an old ticket or enum mentions them.

**Validation:** Widget/route tests on offers and controlled SDK states; sandbox acceptance test with real test prices and cancellation navigation.

### V3-08 Prepare Store products and test environments

**Type:** Configuration. **Notion category:** Monetization. **Work priority:** High.

**Prerequisites:** V3-02, V3-03.

Prepare the configuration of the products and test accounts that match the decided offers.

- [ ] Inventory the developer accounts, app identifiers, products and entitlement mappings actually available; flag those that need the owner.
- [ ] Configure a sandbox environment with verified IDs; separate server secrets/keys from public SDK keys.
- [ ] Check the current platform requirements and the offer variants kept against their official sources during the batch.
- [ ] Document the Android target, and iOS only if included and validated; no phantom product shared by both Stores.
- [ ] Prepare the settings for review before activation; no submission/publication or real price change by this plan.

**Validation:** Configuration/mapping validation and retrieval of the offers in sandbox on the chosen artefact, with no real purchase.

### V3-09 Handle tier changes and end of entitlements without loss

**Type:** Implementation. **Notion category:** Monetization. **Work priority:** High.

**Prerequisites:** V3-04, V3-05, V3-06.

Apply subscription transitions while keeping vocabulary and progress.

- [ ] Implement upgrade/downgrade, cancellation, expiry, refund and grace for the cases actually chosen and supported.
- [ ] Out-of-order or late events do not restore an old revoked entitlement.
- [ ] Handle content and lists above the new quota according to the decision; no silent data loss.
- [ ] Reconnection/offline show a state faithful to the cache and unknown entitlement policy.
- [ ] Operations in progress respect the entitlement validated at the required moment, without switching account during processing.

**Validation:** State machine tests + server events and sandbox transition scenarios; check that the SQLite data is actually kept.

### V3-10 Connect offers, AI usage and the operating budget

**Type:** Operations. **Notion category:** Backend & Sync. **Work priority:** High.

**Prerequisites:** V2-10, V3-03, V3-06.

Evolve the limits with the offers without confusing a subscription with an unlimited budget.

- [ ] Link the billable capabilities to the decided offers and to the server technical limits in a verifiable way.
- [ ] Keep: quota unavailable = no call, concurrency control, cache and shutdown independent of paid entitlements.
- [ ] Recompute real single/multi-user costs and margin before the commercial opening; the 20 EUR of testing do not become a production commitment.
- [ ] Define alerts, restriction, interruption and user communication if the global budget is reached.
- [ ] Avoid double charges on retries, purchase restore and duplicate events; measure without logging private content.

**Validation:** SQL/Deno concurrency/idempotency, saturation simulations and reconciliation of usage/costs; validate the new thresholds only after a decision.

### V3-11 Secure the link between the app account and the purchase account

**Type:** Identity and restore. **Notion category:** Backend & Sync. **Work priority:** High.

**Prerequisites:** V2-06, V3-03.

Prevent a restore or an account switch from assigning purchases to the wrong person.

- [ ] Have the transfer/linking rules between the app account and the Store account decided before implementation.
- [ ] Test existing purchases, a new install, account A/B/A and a restore under another account; no silent merge.
- [ ] Check the identity used by the SDK and the server on each operation and late response.
- [ ] Keep the V1/V2 local progress during a restore or a refused transfer.
- [ ] Document operator recovery without exposing a receipt, token or privileged key to the client.

**Validation:** Session/repository/server tests and multi-account sandbox scenarios; no real purchase needed.

### V3-12 Cover entitlements and purchases in CI

**Type:** Tests and security. **Notion category:** Testing. **Work priority:** High.

**Prerequisites:** V3-04, V3-05, V3-06, V3-07, V3-09, V3-10.

Build reproducible proof of the commercial rules and their security.

- [ ] Run host/native channel tests, PostgreSQL ACL/RLS, transports/Edge and builds with no embedded secrets.
- [ ] Cover M01/M06/M08, untrusted events, unknown entitlements, concurrent quotas and Store/app account linking.
- [ ] Keep deterministic tests with no fake premium mode and no skip replacing real assertions.
- [ ] Isolate fixtures/test credentials and keep the license, dependency and workflow security checks.
- [ ] Clearly define what the mocks prove and what the sandbox/device acceptance test must check.

**Validation:** CI linked to the commit and artefact; real SQL suites and controlled native tests, with the provenance of the checks.

### V3-13 Run acceptance tests of purchases and restores in sandbox on a device

**Type:** Physical acceptance test. **Notion category:** Testing. **Work priority:** High.

**Prerequisites:** V3-08, V3-12.

Validate the real Store path on an identified candidate without triggering a real payment.

- [ ] Test subscription, cancellation, pending, restore after reinstall and account linking in sandbox.
- [ ] Exercise interrupted network, closed app, resumption, expiry/revocation and the supported tier changes.
- [ ] Check displayed prices, product/entitlement mapping, quotas and progress retention on the device.
- [ ] Keep the local core in line with the offline policy, and errors understandable.
- [ ] Record the anonymised test account, Store/environment, device, OS, SHA/artefact and limits; do not declare iOS tested if it was not.

**Validation:** Physical sandbox matrix and reconciliation of the Store/server/client state; neither an SDK mock nor a CI build alone replaces this acceptance test.

### V3-14 Close the commercial and documentation preparation of V3

**Type:** Milestone. **Notion category:** Testing. **Work priority:** High.

**Prerequisites:** V2-19, V3-13.

Prepare a V3 ready for sale without confusing preparation with publication.

- [ ] Offer decisions and every kept batch validated; no applicable Important/`Blocker` finding left open on the final head.
- [ ] Update contracts, PROJECT_STATUS, guides, data policy and support/rollback procedures.
- [ ] Check the current Store requirements, terms of sale/privacy and the obligations that apply at distribution, with official sources and an appropriate review.
- [ ] Check the license of the own code still to be decided, the dependency inventory, models/notices and the Whisper boundary if this engine is present.
- [ ] Gather the sandbox acceptance test, CI, the required reviews and artefacts, with operational costs and monitoring.
- [ ] External publication, commercial activation and real payments remain separate actions to authorise; none is carried out by this plan.

**Validation:** Preparation checklist linked to the decisions, proof and SHAs; normal PR protocol, no integration exception reused.

## Active sources

- [What is actually delivered](../../PROJECT_STATUS.md) and [roadmap](../release-roadmap.md).
- [V1 plan](2026-11-29-offline-v1.md) and [audit triage](../audits/2026-11-28-release-triage.md).
- [Sync and sessions](../synchronization.md).
- [Audio/AI architecture and limits](../stt-improvement-plan.md).
- [Provider budget](../runbooks/provider-budget.md), [E2E environment](../runbooks/e2e-account.md).
- [License boundary and distribution](../runbooks/whisper-gpl-distribution.md).
