#!/usr/bin/env bash
# usage: ./scripts/pickup.sh <issue>   (run by /factory:feature-start)
set -euo pipefail; n=${1:?issue number}; n=${n#\#}; . "$(dirname "$0")/lib.sh"; guard_factory
id=$(change_of "$n"); [ -n "$id" ] || { echo "specs#$n is not a factory card (no App-created change: label)"; exit 1; }
mine=$(me); who() { gh issue view "$n" -R "$ORG/specs" --json assignees -q '[.assignees[].login] | join(",")'; }
w=$(who); [ -z "$w" ] || [ "$w" = "$mine" ] || { echo "specs#$n is assigned to $w — they must unassign first"; exit 1; }
git -C repos/specs fetch -q --prune origin
meta=$(git -C repos/specs show "origin/main:openspec/changes/$id/.openspec.yaml")
for dep in $(yq '.["x-depends-on"] // [] | .[]' <<<"$meta"); do       # convenience; QA enforces the same rule on GitHub
  git -C repos/specs ls-tree -d --name-only origin/main openspec/changes/archive/ | grep -q -- "-$dep\$" && continue
  dn=$(issue_of "$dep"); { [ -n "$dn" ] && verified "$dn"; } || { echo "Blocked: $id depends on $dep, which isn't verified-on-main yet"; exit 1; }
done
gh issue edit "$n" -R "$ORG/specs" --add-assignee @me >/dev/null
w=$(who); [ "$w" = "$mine" ] || { gh issue edit "$n" -R "$ORG/specs" --remove-assignee @me >/dev/null
  echo "Someone took specs#$n at the same moment ($w) — agree who keeps it"; exit 1; }
for r in specs $(yq '.["x-repos"][]' <<<"$meta"); do
  d=$(dir_of "$r"); br="feat/$id"; git -C "$d" fetch -q --prune origin
  [ -z "$(git -C "$d" status --porcelain)" ] || { echo "$r has uncommitted changes — commit them first"; exit 1; }
  def=$(git -C "$d" symbolic-ref --short refs/remotes/origin/HEAD)
  if git -C "$d" rev-parse -q --verify "origin/$br" >/dev/null; then
    git -C "$d" switch -q "$br" 2>/dev/null || git -C "$d" switch -q -c "$br" --track "origin/$br"
  else
    if git -C "$d" rev-parse -q --verify "$br" >/dev/null && \
       [ -n "$(gh pr list -R "$ORG/$r" --head "$br" --state merged --json number -q '.[0].number // empty' 2>/dev/null)" ]; then
      git -C "$d" switch -q "${def#origin/}"; git -C "$d" branch -q -D "$br"; echo "  $r: old $br was merged; starting fresh from main"
    fi
    git -C "$d" switch -q "$br" 2>/dev/null || git -C "$d" switch -q -c "$br" "$def"
  fi
done
mkdir -p .factory; echo "$id" > .factory/active-feature; yq '.["x-prd"] // ""' <<<"$meta" > .factory/active-prd
./scripts/history.sh log "$id" 5 "picked up specs#$n" || true
echo "$id"
