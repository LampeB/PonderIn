---
status: accepted
date: 2026-11-28
owners:
  - Thomas
supersedes:
  - 2026-11-28-review-corrections-and-cycles.md
---

# Catch-up exception for main and separate audits

> **Partly superseded** on 1 December 2026 by the
> [review before GitHub](2026-12-01-review-before-github.md): PR no. 2 is
> merged; the integration-v1 attestation, the bot and the approval required
> for later PRs are removed.

## Context

PR no. 2 contains almost the whole evolution of the application since main.
Reviewing its diff amounts to auditing the whole product. The first cycle of
twenty passes, then ten passes of the second one, did not converge; their
reports and fixes are kept. Pass 10 finds thirteen Importants, addressed
together in `46ec64202a4e88fda9f21c63167db7cf1232bdcf`.

## User decision

Thomas explicitly accepts: "Yes, an exception for this integration, then
separate audits". For this PR only, replace the requirement of two clean
passes with the handling of the known Bloquant/Important findings and a green
CI on the final head. Cycle 2 is closed at ten passes, **without convergence
(0/2)**. No PROPRE (clean) verdict is invented and no severity is downgraded.

The eight CI checks with their provenance, resolved conversations, the bot's
admissible approval and the protected merge remain mandatory. The bot checks
an attestation separate from the exception, bound to the head SHA, to the
original base and to the fix commit. Its text describes the exception and the
lack of convergence. The protections of main are not lowered.

The exception is limited to PR no. 2 of the GitHub repository with id
1126028257, on base `179f9ae0b34fe7c469b73d59ee4d25ef61515f9e`, with the fix
commit above as an ancestor. It becomes unusable after the merge or as soon as
that base changes. The existing approval bootstrap stays bounded to the two
files, the owner and the exact operating SHA.

After this catch-up, the general audits have their own work list. Their
findings are fixed in targeted PRs, under the normal protocol: four open
missions, fixes of the findings then two clean passes on the same SHA, CI and
approval. There is no implicit third integration cycle. The limits before beta
stay in PROJECT_STATUS.

This decision only replaces the convergence condition and the continuation of
the cycle of this integration; the general rules for future PRs remain.

## References

- [Validation protocol](../pr-validation.md)
- [Cycle 2 and fixes](../archive/reviews/2026-11-28-integration-cycle2.md)
- [Project status](../../PROJECT_STATUS.md)
