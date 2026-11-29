#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# scripts/revert-feature.sh: open revert PRs for a merged change.
#
# usage: ./scripts/revert-feature.sh <change-id>        (run by /factory:feature-revert)
#
# Every repo that merged a feat/<id> PR gets one revert/<id> PR that reverts that PR's squash commit.
# If the revert conflicts, later work builds on the change, and the fix has to go forward instead.
# -----------------------------------------------------------------------------
set -euo pipefail
id=${1:?change id}
. "$(dirname "$0")/lib.sh"
guard_factory

branch="revert/$id"
issue=$(issue_of "$id")
[ -n "$issue" ] || die "No App-created card for $id"

for repo in $(repos); do
  # The squash commit the feat/<id> PR left on the default branch. A repo without one has nothing to revert.
  sha=$(gh pr list -R "$ORG/$repo" --head "feat/$id" --state merged --json mergeCommit -q '.[0].mergeCommit.oid // empty')
  [ -n "$sha" ] || continue

  dir=$(dir_of "$repo")
  is_clean "$dir" || die "STOP  $repo has uncommitted changes"
  git -C "$dir" fetch -q origin
  origin_default=$(default_ref "$dir")

  # (Re)build revert/<id> from the default branch, with one revert commit on top.
  git -C "$dir" switch -q -C "$branch" "$origin_default"
  git -C "$dir" revert --no-edit "$sha" || {
    git -C "$dir" revert --abort
    die "CONFLICT reverting $repo: later work builds on it — fix forward instead"
  }
  git -C "$dir" push -q --force-with-lease -u origin "$branch"   # only ever our own revert branch

  # Open the PR unless one is already open (a re-run just updates the branch).
  gh pr view "$branch" -R "$ORG/$repo" --json state -q 'select(.state == "OPEN")' 2>/dev/null | grep -q . \
    || gh pr create -R "$ORG/$repo" --head "$branch" --title "revert($id): $repo" \
         --body "Reverts \`$id\` (squash commit $sha). Refs $ORG/specs#$issue."
done
./scripts/history.sh log "$id" 10 "revert PRs opened" || true
