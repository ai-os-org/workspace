#!/usr/bin/env bash
# usage: ./scripts/merge-feature.sh <change-id> [--revert]   (run by /factory:feature-merge and /factory:feature-revert)
# GitHub is the gate (factory/qa from the App on each PR head). This only merges in order and stops at the first refusal.
set -euo pipefail; id=${1:?change id}; head=feat/$id; order="cat"; [ "${2:-}" = --revert ] && { head=revert/$id; order="reverse"; }
. "$(dirname "$0")/lib.sh"; guard_factory
for r in $(repos | $order); do
  n=$(gh pr list -R "$ORG/$r" --head "$head" --state open --json number,headRepositoryOwner \
      -q ".[] | select(.headRepositoryOwner.login == \"$ORG\") | .number" | head -1)
  [ -n "$n" ] || continue
  qa=$(gh pr view "$n" -R "$ORG/$r" --json statusCheckRollup -q '[(.statusCheckRollup // [])[] | select(.context == "factory/qa")][0].state // "MISSING"')
  [ "$qa" = SUCCESS ] || { echo "$r#$n: factory/qa is $qa on its head — run QA first"; exit 1; }
  gh pr merge "$n" -R "$ORG/$r" --squash || { echo "GitHub refused $r#$n — see the PR"; exit 1; }
  echo "merged $r#$n"
done
./scripts/history.sh log "$id" 10 "merged $head PRs" || true
