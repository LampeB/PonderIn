#!/usr/bin/env bash
# Collect the reports of one night for the test dashboard (lot 3 of
# docs/plans/2026-12-04-test-dashboard.md, docs/tests/README.md "Nightly
# publication"). Run by .github/workflows/test-dashboard-nightly.yml with
# GH_TOKEN (actions: read), GH_REPO and GITHUB_RUN_ID.
#
#   tool/test_dashboard_reports.sh <folder>
#
# Writes into <folder>:
# - flutter.json and server.json from this run; a level whose job wrote no
#   report gets a "no test results" entry, so the page says it is broken;
# - e2e-android-*.json from the last nightly E2E run (dispatched by
#   e2e-nightly.yml, so github-actions[bot] with the target `all`) of the
#   last 24 hours, when there is one. Manual E2E runs are left out.
set -euo pipefail

out=${1:?usage: test_dashboard_reports.sh <folder>}
mkdir -p "$out"
work=$(mktemp -d)

fetch() { # <run id> <artifact name or pattern> <folder>
  gh run download "$1" --pattern "$2" --dir "$3" >/dev/null 2>&1 || true
}

fetch "$GITHUB_RUN_ID" test-report-flutter "$work/flutter"
fetch "$GITHUB_RUN_ID" test-report-server "$work/server"
if [[ -f $work/flutter/test-report-flutter/flutter.json ]]; then
  cp "$work/flutter/test-report-flutter/flutter.json" "$out/flutter.json"
else
  echo 'No Flutter report: recorded as a broken run.'
  python3 tool/test_report.py junit --expect-results --level unit --platform host \
    --runner-outcome failure --prefix test -o "$out/flutter.json"
fi
if [[ -f $work/server/test-report-server/server.json ]]; then
  cp "$work/server/test-report-server/server.json" "$out/server.json"
else
  echo 'No server report: recorded as a broken run.'
  python3 tool/test_report.py junit --expect-results --level server --platform deno \
    --runner-outcome failure --prefix supabase/functions -o "$out/server.json"
fi

broken_e2e() { # <reason> [run id]: the E2E level as a broken run, linked to its run
  echo "$1: E2E recorded as a broken run."
  GITHUB_RUN_ID=${2:-$GITHUB_RUN_ID} python3 tool/test_report.py junit --expect-results \
    --level e2e --platform android --runner-outcome failure --prefix patrol_test \
    -o "$out/e2e-android-missing.json"
}

since=$(date -u -d '24 hours ago' +%Y-%m-%dT%H:%M:%SZ)
if ! e2e_run=$(gh api "repos/$GH_REPO/actions/workflows/e2e.yml/runs?branch=main&event=workflow_dispatch&status=completed&per_page=20" \
  --jq "[.workflow_runs[] | select(.triggering_actor.login == \"github-actions[bot]\" and .created_at >= \"$since\")][0].id // empty"); then
  broken_e2e 'The E2E runs could not be listed'
elif [[ -z $e2e_run ]]; then
  echo 'No nightly E2E run in the last 24 hours: E2E left out tonight.'
else
  echo "Nightly E2E run: $e2e_run"
  mkdir -p "$work/e2e"
  mkdir -p "$work/e2e"
  fetch "$e2e_run" 'test-report-e2e-android-*' "$work/e2e"
  find "$work/e2e" -name 'e2e-android-*.json' -exec cp {} "$out/" \;
  # A run that wrote no report (suites job failed, run cancelled) is not a green night.
  if ! compgen -G "$out/e2e-android-*.json" >/dev/null; then
    broken_e2e "Nightly E2E run $e2e_run has no report" "$e2e_run"
  fi
fi
ls "$out"
