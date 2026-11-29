#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# scripts/sync-main.sh: merge the latest default branch into feat/<id>, in specs and every repo the change touches.
#
# usage: ./scripts/sync-main.sh <change-id>        (run by /factory:feature-sync). Re-run it after resolving a conflict.
#
# It merges rather than rebases, so the shared feature branch never needs a force-push.
# The merged heads are new, so they need verify and QA again.
# -----------------------------------------------------------------------------
set -euo pipefail
id=${1:?change id}
. "$(dirname "$0")/lib.sh"
guard_factory

branch="feat/$id"
for repo in specs $(change_repos "$id"); do
  dir=$(dir_of "$repo")
  if [ "$(git -C "$dir" branch --show-current)" != "$branch" ]; then
    echo "skip   $repo (not on $branch)"
    continue
  fi
  is_clean "$dir" || die "STOP   $repo has uncommitted changes (finish the conflict resolution first)"

  git -C "$dir" fetch -q origin
  origin_default=$(default_ref "$dir")
  if git -C "$dir" merge-base --is-ancestor "$origin_default" HEAD; then
    echo "ok     $repo (already contains $origin_default)"
    continue
  fi

  if git -C "$dir" merge -q --no-edit "$origin_default"; then
    echo "merged $origin_default into $repo"
  else
    # Leave the merge in progress for the agent (or person) to resolve.
    echo "CONFLICT in $repo:"
    git -C "$dir" diff --name-only --diff-filter=U | sed 's/^/  /'
    die "Resolve, then ./scripts/git.sh $repo add <files> && ./scripts/git.sh $repo commit --no-edit, and run this again."
  fi
done
./scripts/history.sh log "$id" 6 "synced with main" || true
echo "Next: /factory:feature-verify → /factory:feature-pr → /factory:feature-qa (the new heads need QA)"
