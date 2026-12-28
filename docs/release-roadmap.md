# PonderIn — release roadmap

**Decision of 28 November 2026**, with confirmation that FSRS is kept.
This page describes the product target; it does not declare the decoupling
delivered. See the [decision](decisions/2026-11-28-offline-v1-and-release-phases.md) and
[the state of the code](../PROJECT_STATUS.md).
The [V1 offline](plans/2026-11-29-offline-v1.md),
[V2 accounts and AI](plans/2026-11-29-accounts-ai-v2.md) and
[V3 subscriptions](plans/2026-11-29-subscriptions-v3.md) delivery plans detail
the batches, their prerequisites and their acceptance criteria; tickets are
followed in Notion and the contracts stay in Obsidian/Git.

## The three releases

| Version | Decided scope |
| --- | --- |
| **V1** | 100 % offline app; hands-free quiz mode with on-device voice and recognition (the phone's online speech service only as a fallback, with consent; the same service told to stay offline needs none, for a language installed in it); no AI, remote TTS/STT, adaptive exercises, social, subscription, account or sign-in. FSRS spaced repetition kept. |
| **V2** | Return of accounts and AI, as additions to the local foundation. |
| **V3** | Subscription tiers added. Prices, tiers and caps to be defined later. |

These product versions are distinct from the V3 art direction and from the
names of the old mockups. Social stays out of V1; its possible return is not
planned. The hands-free quiz mode is kept in V1 ([decision of 30 November](decisions/2026-11-30-v1-hands-free-quiz.md)). The return of remote voice services and adaptive exercises is still to be scoped.

## The V1 local foundation

Bundled lists and content, vocabulary editing, flashcards, typed answers, FSRS
dates, history and statistics make up the existing foundation compatible with
this target. Pre-written lessons can be read without AI. Local reminders stay
compatible with offline use.

FSRS adapts review dates locally; that stays allowed. Adaptive exercises are
excluded, even when they do not call a server.
Decision of 29 November: the V1 drills are **fixed exercises written in
advance**, with answer keys and declared variants; drills generated from known
vocabulary and any adaptive exercise arrive in V2 with AI. V1 covers **six
directions** (FR→KO, EN→KO, KO→FR, KO→EN, FR→EN, EN→FR), the current A1
catalogue, written lessons for every rule and Level 0 hangul without audio.
See the [V1 content decision](decisions/2026-11-29-v1-content-scope.md).

File imports/exports are compatible with V1. Sharing by link, remote sync and
downloads during use are not. Limits and gates tied to commercial offers have
no role in V1; technical validation and resource bounds are still needed.

## What 100 % offline means

The check must cover a fresh install, then extended use with the network
unavailable:

- immediate access with no remote account, sign-in or anonymous account
  creation;
- catalogue, translations, fonts and required resources bundled;
- local seeding, list creation/file import, study, FSRS, session summary and
  statistics;
- data kept after closing and restarting, including on a write failure;
- no account, purchase, AI or remote voice SDK initialised by the V1 journey;
- no provider request; microphone capture only in a started voice or hands-free quiz,
  Whisper model downloaded only after consent, voice sent to the phone's online
  speech service only after consent, when the engine that listens on the
  phone did not recognise the right answer or the phone has none
  ([decision of 24 December](decisions/2026-12-24-online-speech-fallback.md)),
  or told to stay offline, for a language installed in that service
  ([decision of 27 December](decisions/2026-12-27-google-offline-engine.md));
- no menus, paywalls or offer quotas leading to a postponed feature, with
  consistent navigation and texts.

The build and the development tools may download their dependencies.
The promise is about the installed app and its use, from the first opening.
The mere absence of a sign-in screen is not proof of this promise.

## Decoupling to carry out

Before V1-04 the code initialised Supabase and RevenueCat at startup. The router
depends on the Supabase session and many providers read `currentUser` to
identify the owner of lists and progress. Seeding and reminders are also tied
to the authenticated identity.

The work must therefore start by defining the local identity and the scope of
its data, then separate startup and the consumers of the local core.
Future branches must not reintroduce a hidden dependency on Auth to read or
save local progress.

The current data must be kept. The choice of which data set to carry over
must be made before migration; caches of several accounts are not merged
implicitly. The V1→V2 transition must keep local progress that can be linked
to an account without starting from zero.

## Items to scope before their implementation batches

- Local identity model and carry-over of existing data: decided in the
  [local identity specification](plans/2026-12-18-local-identity.md).
- Exportable local backup including progress: recommended, but format,
  restore and scope are still to be specified. The existing vocabulary export
  is not presented as a full backup of the app.
- Sync and linking of a local profile to the V2 account.
- Order in which AI/voice features return, and technical cost limits in V2,
  even before V3 subscriptions arrive.

The return of accounts and AI does not on its own decide the return of all of
sync, sharing by link, voice or adaptive exercises. These capabilities have
conditional batches in the V2 plan. The current test budget stays at
EUR 20/month according to the [provider runbook](runbooks/provider-budget.md),
until a decision revises it; it is not a subscription price.
M01, self-granting of entitlements, is owned by V2-04 before those
entitlements are used; V3-03 checks it does not regress.

## Checks and priorities

The [audit triage](audits/2026-11-28-release-triage.md) attaches the 22
findings to this trajectory without changing their original severities. The V1
priority is on the durability of grades, typed-answer grading, local imports,
navigation, accessibility, statistics and kept reminders.

Postponed risks must be handled before their feature is reactivated.
An excluded feature will be considered absent from V1 only after its journey,
its startup, its dependencies and its permissions have been checked.

PR reviews stay targeted and follow the
[validation protocol](pr-validation.md). This change of scope does not
restart a global audit as a condition of each release.
