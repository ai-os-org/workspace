#!/usr/bin/env bash
# usage: ./scripts/closeout-feature.sh <change-id>   (run by /factory:feature-closeout) — safe to re-run
set -euo pipefail; id=${1:?change id}; . "$(dirname "$0")/lib.sh"; guard_factory; br="feat/$id"; ab="spec/archive-$id"
issue=$(issue_of "$id"); [ -n "$issue" ] || { echo "No App-created card for $id"; exit 1; }
verified "$issue" || { echo "specs#$issue isn't verified-on-main yet — run /factory:feature-merge"; exit 1; }
if [ "$(git -C repos/specs branch --show-current)" = "$br" ]; then
  git -C repos/specs add -A "openspec/changes/$id"; git -C repos/specs diff --cached --quiet || git -C repos/specs commit -q -m "wip($id): tasks"
  git -C repos/specs push -q origin "$br" || true; fi
url=$(gh pr list -R "$ORG/specs" --head "$ab" --state open --json url -q '.[0].url // empty')
if [ -z "$url" ]; then
  git -C repos/specs fetch -q origin
  if git -C repos/specs cat-file -e "origin/main:openspec/changes/$id/.openspec.yaml" 2>/dev/null; then
    [ -z "$(git -C repos/specs status --porcelain)" ] || { echo "STOP  specs has uncommitted changes"; exit 1; }
    git -C repos/specs switch -q -C "$ab" origin/main
    if git -C repos/specs rev-parse -q --verify "origin/$br" >/dev/null; then git -C repos/specs checkout "origin/$br" -- "openspec/changes/$id/tasks.md"; fi
    ( cd repos/specs && OPENSPEC_TELEMETRY=0 openspec archive "$id" -y && openspec validate --all --strict --no-interactive )
    git -C repos/specs add -A && git -C repos/specs commit -q -m "archive: $id"
    git -C repos/specs push -q --force-with-lease -u origin "$ab"
    url=$(gh pr create -R "$ORG/specs" --head "$ab" --base main --title "archive: $id" --body "Archives \`$id\` (verified on main). Closes #$issue")
  else echo "$id is already archived on main"; fi
fi
if [ -n "$url" ]; then gh pr merge "$url" --auto --squash 2>/dev/null || true; echo "Archive PR: $url — merging it closes specs#$issue (card → Done)"; fi
git -C repos/specs switch -q main 2>/dev/null && git -C repos/specs merge -q --ff-only origin/main || true
git -C repos/specs push -q origin --delete "$br" 2>/dev/null || true; git -C repos/specs branch -q -D "$br" 2>/dev/null || true
for r in $(repos); do     # back to default branches; drop local feature branches that merged as-is
  d=$(dir_of "$r"); [ "$(git -C "$d" branch --show-current)" = "$br" ] || continue
  [ -z "$(git -C "$d" status --porcelain)" ] || { echo "keep  $r (uncommitted changes)"; continue; }
  mh=$(gh pr list -R "$ORG/$r" --head "$br" --state merged --json headRefOid -q '.[0].headRefOid // empty')
  def=$(git -C "$d" symbolic-ref --short refs/remotes/origin/HEAD); git -C "$d" switch -q "${def#origin/}"; git -C "$d" merge -q --ff-only "$def" || true
  if [ -n "$mh" ] && [ "$(git -C "$d" rev-parse "$br")" = "$mh" ]; then git -C "$d" branch -q -D "$br"; echo "clean $r"; else echo "keep  $r ($br has unmerged commits)"; fi
done
rm -f .factory/active-feature
./scripts/history.sh log "$id" 11 "closed out ${url:-}" || true
