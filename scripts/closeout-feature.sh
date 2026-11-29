#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# scripts/closeout-feature.sh: finish a change after it's merged and verified on main.
#
# usage: ./scripts/closeout-feature.sh <change-id>        (run by /factory:feature-closeout). Safe to re-run.
#
#   1. refuses until the App has labelled the card verified-on-main
#   2. saves the last task ticks on feat/<id> in specs
#   3. opens the archive PR in specs (spec/archive-<id>): `openspec archive` moves the change into
#      openspec/changes/archive/ and merges its delta specs into openspec/specs/
#   4. sets that PR to auto-merge. Merging it closes the card, which moves it to Done
#   5. puts specs and every code repo back on the default branch and deletes the feat/<id> branches,
#      but only branches that were merged exactly as they are
# -----------------------------------------------------------------------------
set -euo pipefail
id=${1:?change id}
. "$(dirname "$0")/lib.sh"
guard_factory

branch="feat/$id"
archive_branch="spec/archive-$id"
specs=repos/specs

# 1. Only a change the App has marked verified-on-main can be closed out.
issue=$(issue_of "$id")
[ -n "$issue" ] || die "No App-created card for $id"
verified "$issue" || die "specs#$issue isn't verified-on-main yet — run /factory:feature-merge"

# 2. Save the last task ticks on the feature branch. Best effort: the push fails harmlessly if the branch is gone.
if [ "$(git -C "$specs" branch --show-current)" = "$branch" ]; then
  git -C "$specs" add -A "openspec/changes/$id"
  git -C "$specs" diff --cached --quiet || git -C "$specs" commit -q -m "wip($id): tasks"
  git -C "$specs" push -q origin "$branch" || true
fi

# 3. Open the archive PR, unless one is already open (or the change is already archived on main).
url=$(gh pr list -R "$ORG/specs" --head "$archive_branch" --state open --json url -q '.[0].url // empty')
if [ -z "$url" ]; then
  git -C "$specs" fetch -q origin
  if git -C "$specs" cat-file -e "origin/main:openspec/changes/$id/.openspec.yaml" 2>/dev/null; then
    is_clean "$specs" || die "STOP  specs has uncommitted changes"

    # Start from main and bring over the final tasks.md (with its ticks) from the feature branch, if it still exists.
    git -C "$specs" switch -q -C "$archive_branch" origin/main
    if git -C "$specs" rev-parse -q --verify "origin/$branch" >/dev/null; then
      git -C "$specs" checkout "origin/$branch" -- "openspec/changes/$id/tasks.md"
    fi

    # Archive the change. The result must still pass strict validation, as CI will check.
    ( cd "$specs" && OPENSPEC_TELEMETRY=0 openspec archive "$id" -y && openspec validate --all --strict --no-interactive )
    git -C "$specs" add -A && git -C "$specs" commit -q -m "archive: $id"

    # This branch belongs to this script and is rebuilt from main on every run, so a force-push (with lease) is safe.
    git -C "$specs" push -q --force-with-lease -u origin "$archive_branch"
    url=$(gh pr create -R "$ORG/specs" --head "$archive_branch" --base main --title "archive: $id" \
      --body "Archives \`$id\` (verified on main). Closes #$issue")
  else
    echo "$id is already archived on main"
  fi
fi

# 4. Auto-merge the archive PR once its checks and review pass. Only the specs repo allows auto-merge.
if [ -n "$url" ]; then
  gh pr merge "$url" --auto --squash 2>/dev/null || true
  echo "Archive PR: $url — merging it closes specs#$issue (card → Done)"
fi

# 5a. specs: back to an up-to-date main; delete the feature branch on GitHub and here.
git -C "$specs" switch -q main 2>/dev/null && git -C "$specs" merge -q --ff-only origin/main || true
git -C "$specs" push -q origin --delete "$branch" 2>/dev/null || true
git -C "$specs" branch -q -D "$branch" 2>/dev/null || true

# 5b. Code repos: back to the default branch. Delete feat/<id> only if it still points at the commit its PR merged;
#     anything else would lose local commits, so it's kept and reported.
for repo in $(repos); do
  dir=$(dir_of "$repo")
  [ "$(git -C "$dir" branch --show-current)" = "$branch" ] || continue
  if ! is_clean "$dir"; then
    echo "keep  $repo (uncommitted changes)"
    continue
  fi
  merged=$(merged_head "$repo" "$branch")
  origin_default=$(default_ref "$dir")
  git -C "$dir" switch -q "${origin_default#origin/}"
  git -C "$dir" merge -q --ff-only "$origin_default" || true
  if [ -n "$merged" ] && [ "$(git -C "$dir" rev-parse "$branch")" = "$merged" ]; then
    git -C "$dir" branch -q -D "$branch"
    echo "clean $repo"
  else
    echo "keep  $repo ($branch has unmerged commits)"
  fi
done

# Nothing is active on this machine any more.
rm -f .factory/active-feature
./scripts/history.sh log "$id" 11 "closed out ${url:-}" || true
