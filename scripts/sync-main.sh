#!/usr/bin/env bash
# usage: ./scripts/sync-main.sh <change-id>   (run by /factory:feature-sync)
set -euo pipefail; id=${1:?change id}; . "$(dirname "$0")/lib.sh"; guard_factory; br="feat/$id"
for r in specs $(yq '.["x-repos"][]' "repos/specs/openspec/changes/$id/.openspec.yaml"); do
  d=$(dir_of "$r"); [ "$(git -C "$d" branch --show-current)" = "$br" ] || { echo "skip   $r (not on $br)"; continue; }
  [ -z "$(git -C "$d" status --porcelain)" ] || { echo "STOP   $r has uncommitted changes (finish the conflict resolution first)"; exit 1; }
  git -C "$d" fetch -q origin; def=$(git -C "$d" symbolic-ref --short refs/remotes/origin/HEAD)
  if git -C "$d" merge-base --is-ancestor "$def" HEAD; then echo "ok     $r (already contains $def)"; continue; fi
  if git -C "$d" merge -q --no-edit "$def"; then echo "merged $def into $r"
  else echo "CONFLICT in $r:"; git -C "$d" diff --name-only --diff-filter=U | sed 's/^/  /'
       echo "Resolve, then ./scripts/git.sh $r add <files> && ./scripts/git.sh $r commit --no-edit, and run this again."; exit 1; fi
done
./scripts/history.sh log "$id" 6 "synced with main" || true
echo "Next: /factory:feature-verify → /factory:feature-pr → /factory:feature-qa (the new heads need QA)"
