#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# scripts/merge-feature.sh: squash-merge a change's PRs, repo by repo.
#
# usage: ./scripts/merge-feature.sh <change-id> [--revert]
#        (run by /factory:feature-merge, and by /factory:feature-revert with --revert)
#
# GitHub is the gate: each repo's ruleset requires a green factory/qa (set by the App) on the PR head.
# This script only merges in the right order and stops at the first refusal:
#   - feat/<id> PRs merge in merge order (the order of repos in repos.yaml)
#   - revert/<id> PRs merge in reverse order, undoing the merges last-first
# -----------------------------------------------------------------------------
set -euo pipefail
id=${1:?change id}
head=feat/$id
order="cat"   # the filter that orders the repo list: cat (as is) or reverse
if [ "${2:-}" = --revert ]; then
  head=revert/$id
  order=reverse
fi
. "$(dirname "$0")/lib.sh"
guard_factory

for repo in $(repos | $order); do
  pr=$(open_pr "$repo" "$head")
  [ -n "$pr" ] || continue

  # GitHub would refuse the merge anyway; checking first gives a clearer message.
  qa=$(gh pr view "$pr" -R "$ORG/$repo" --json statusCheckRollup \
    -q '[(.statusCheckRollup // [])[] | select(.context == "factory/qa")][0].state // "MISSING"')
  [ "$qa" = SUCCESS ] || die "$repo#$pr: factory/qa is $qa on its head — run QA first"

  gh pr merge "$pr" -R "$ORG/$repo" --squash || die "GitHub refused $repo#$pr — see the PR"
  echo "merged $repo#$pr"
done
./scripts/history.sh log "$id" 10 "merged $head PRs" || true
