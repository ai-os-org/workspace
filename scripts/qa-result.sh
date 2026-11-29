#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# scripts/qa-result.sh: wait for a qa-e2e run and report how it ended.
#
# usage: ./scripts/qa-result.sh <change-id> [--main] [--revert]
#        (run by /factory:feature-qa, /factory:feature-merge and /factory:feature-revert, after request-qa.sh)
#
# It waits in bounded slices (QA_WAIT_SECONDS, default 480) so an agent's command never times out. When time runs
# out it exits 3: call it again. The App has already acted on the result (status check, card, labels); this only
# reports it, and on failure names the job and step that failed.
#
# exit: 0 success · 1 failed (or no run found) · 3 still running, call again
# -----------------------------------------------------------------------------
set -euo pipefail
id=${1:?change id}
shift
. "$(dirname "$0")/lib.sh"
parse_qa_flags "$@"   # sets mode and revert

issue=$(issue_of "$id")
[ -n "$issue" ] || die "No App-created card for $id"
title=$(qa_title "$mode" "$revert" "$issue")

# Find the run: the id request-qa.sh recorded, if it's still the right run; otherwise the newest run with this title.
run=$(cat .factory/qa-run 2>/dev/null || true)
if [ -z "$run" ] || [ "$(gh run view "$run" -R "$ORG/workspace" --json displayTitle -q .displayTitle)" != "$title" ]; then
  run=$(gh run list -R "$ORG/workspace" -w qa-e2e.yml -b main -L 30 --json databaseId,displayTitle \
    -q "[.[] | select(.displayTitle == \"$title\")][0].databaseId // empty")
fi
[ -n "$run" ] || die "No '$title' run found"
link="https://github.com/$ORG/workspace/actions/runs/$run"

# Wait until it completes, or until this slice's time runs out.
deadline=$(( $(date +%s) + ${QA_WAIT_SECONDS:-480} ))
until [ "$(gh run view "$run" -R "$ORG/workspace" --json status -q .status)" = completed ]; do
  [ "$(date +%s)" -lt "$deadline" ] || die "STILL RUNNING: $link — run this again" 3
  sleep 20
done

conclusion=$(gh run view "$run" -R "$ORG/workspace" --json conclusion -q .conclusion)
rm -f .factory/qa-run
./scripts/history.sh log "$id" "$(qa_stage "$mode")" "$title: $conclusion" || true

# On failure, name the failed jobs and steps, so the skill can say why (dependency gate, red CI, tests, scenarios).
if [ "$conclusion" != success ]; then
  gh run view "$run" -R "$ORG/workspace" --json jobs \
    -q '.jobs[] | select(.conclusion == "failure") | "  failed: \(.name) → \([.steps[] | select(.conclusion == "failure") | .name] | join(", "))"' || true
fi
echo "$title: $conclusion — $link"
[ "$conclusion" = success ]
