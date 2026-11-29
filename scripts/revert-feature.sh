#!/usr/bin/env bash
# usage: ./scripts/revert-feature.sh <change-id>   (run by /factory:feature-revert)
# One revert/<id> PR per repo that merged a feat/<id> PR, reverting its squash commit.
set -euo pipefail; id=${1:?change id}; . "$(dirname "$0")/lib.sh"; guard_factory; rb="revert/$id"
issue=$(issue_of "$id"); [ -n "$issue" ] || { echo "No App-created card for $id"; exit 1; }
for r in $(repos); do
  sha=$(gh pr list -R "$ORG/$r" --head "feat/$id" --state merged --json mergeCommit -q '.[0].mergeCommit.oid // empty')
  [ -n "$sha" ] || continue
  d=$(dir_of "$r"); [ -z "$(git -C "$d" status --porcelain)" ] || { echo "STOP  $r has uncommitted changes"; exit 1; }
  git -C "$d" fetch -q origin; def=$(git -C "$d" symbolic-ref --short refs/remotes/origin/HEAD)
  git -C "$d" switch -q -C "$rb" "$def"
  git -C "$d" revert --no-edit "$sha" || { git -C "$d" revert --abort; echo "CONFLICT reverting $r: later work builds on it — fix forward instead"; exit 1; }
  git -C "$d" push -q --force-with-lease -u origin "$rb"          # our own revert branch only
  gh pr view "$rb" -R "$ORG/$r" --json state -q 'select(.state == "OPEN")' 2>/dev/null | grep -q . \
    || gh pr create -R "$ORG/$r" --head "$rb" --title "revert($id): $r" --body "Reverts \`$id\` (squash commit $sha). Refs $ORG/specs#$issue."
done
./scripts/history.sh log "$id" 10 "revert PRs opened" || true
