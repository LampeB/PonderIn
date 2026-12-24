# Runbooks

Short, checkable operating procedures, maintained with the code.
They never contain secrets.

| Procedure | Use |
| --- | --- |
| [Documentation and commits](documentation-and-commits.md) | Install the documentation guard and prepare a commit |
| [Local setup](../SETUP.md#getting-started) | Install the dependencies, run the app, build and inspect the release APK |
| [Acceptance testing on staging](recette-staging.md) | Set up the test relay and build the acceptance-testing app |
| [E2E accounts](e2e-account.md) | Prepare the accounts of the suites outside V1 (V1 needs none: [E2E suites of V1](../nightly-e2e.md)) |
| [Tests](../tests/README.md) | Choose and run the right suite |
| [AI provider budget](provider-budget.md) | Prepare and follow the beta cap on cloud calls |
| [Local Whisper distribution](whisper-gpl-distribution.md) | Check the licence boundary before any distribution |

When a procedure fails or becomes ambiguous, fix this runbook in the same
batch as the change that makes it necessary.
