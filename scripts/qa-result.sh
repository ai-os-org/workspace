#!/usr/bin/env bash
# usage: ./scripts/qa-result.sh <change-id> [--main] [--revert] — waits in bounded slices (exit 3 = call again); the App already acted
set -euo pipefail; id=${1:?change id}; shift; mode="pr"; revert=false
for a in "$@"; do case "$a" in --main) mode=main ;; --revert) revert=true ;; esac; done
. "$(dirname "$0")/lib.sh"
issue=$(issue_of "$id"); [ -n "$issue" ] || { echo "No App-created card for $id"; exit 1; }
title="$([ $mode = main ] && echo 'Main e2e' || echo QA)$($revert && echo ' revert' || true) specs#$issue"
run=$(cat .factory/qa-run 2>/dev/null || true)
if [ -z "$run" ] || [ "$(gh run view "$run" -R "$ORG/workspace" --json displayTitle -q .displayTitle)" != "$title" ]; then
  run=$(gh run list -R "$ORG/workspace" -w qa-e2e.yml -b main -L 30 --json databaseId,displayTitle -q "[.[] | select(.displayTitle == \"$title\")][0].databaseId // empty"); fi
[ -n "$run" ] || { echo "No '$title' run found"; exit 1; }
link="https://github.com/$ORG/workspace/actions/runs/$run"; deadline=$(( $(date +%s) + ${QA_WAIT_SECONDS:-480} ))
until [ "$(gh run view "$run" -R "$ORG/workspace" --json status -q .status)" = completed ]; do
  [ "$(date +%s)" -lt "$deadline" ] || { echo "STILL RUNNING: $link — run this again"; exit 3; }; sleep 20; done
c=$(gh run view "$run" -R "$ORG/workspace" --json conclusion -q .conclusion); rm -f .factory/qa-run
./scripts/history.sh log "$id" "$([ $mode = pr ] && echo 9 || echo 10)" "$title: $c" || true
if [ "$c" != success ]; then   # name the step that failed, so the skill can say why (dependency gate, red CI, tests, scenarios)
  gh run view "$run" -R "$ORG/workspace" --json jobs \
    -q '.jobs[] | select(.conclusion == "failure") | "  failed: \(.name) → \([.steps[] | select(.conclusion == "failure") | .name] | join(", "))"' || true
fi
echo "$title: $c — $link"; [ "$c" = success ]
