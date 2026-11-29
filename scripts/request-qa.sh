#!/usr/bin/env bash
# usage: ./scripts/request-qa.sh <change-id> [--main] [--revert] — starts one qa-e2e run from main and records its id
set -euo pipefail; id=${1:?change id}; shift; mode="pr"; revert=false
for a in "$@"; do case "$a" in --main) mode=main ;; --revert) revert=true ;; esac; done
. "$(dirname "$0")/lib.sh"; guard_factory
issue=$(issue_of "$id"); [ -n "$issue" ] || { echo "No App-created card for $id"; exit 1; }
if [ "$mode" = pr ]; then ./scripts/feature-status.sh "$id" "$($revert && echo revert || true)" || { echo "PRs are not all green — QA not requested"; exit 1; }; fi
title="$([ $mode = main ] && echo 'Main e2e' || echo QA)$($revert && echo ' revert' || true) specs#$issue"
runs() { gh run list -R "$ORG/workspace" -w qa-e2e.yml -b main -L 30 --json databaseId,displayTitle -q "[.[] | select(.displayTitle == \"$title\") | .databaseId]"; }
before=$(runs | jq 'max // 0')
gh workflow run qa-e2e.yml -R "$ORG/workspace" --ref main -f issue="$issue" -f mode="$mode" -f revert="$revert"
run=""; for _ in $(seq 1 30); do run=$(runs | jq -r --argjson b "$before" '[.[] | select(. > $b)] | max // empty'); [ -n "$run" ] && break; sleep 2; done
mkdir -p .factory; [ -z "$run" ] || echo "$run" > .factory/qa-run
./scripts/history.sh log "$id" "$([ $mode = pr ] && echo 9 || echo 10)" "$title requested ${run:-}" || true
echo "$title started${run:+: https://github.com/$ORG/workspace/actions/runs/$run}"
