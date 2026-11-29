#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# scripts/pickup.sh: take a card and set up its branches on this machine.
#
# usage: ./scripts/pickup.sh <issue>        (run by /factory:feature-start; "12" and "#12" both work)
#
#   1. checks the issue is a factory card (created by the App, labelled change:<id>)
#   2. refuses a card that's assigned to someone else
#   3. refuses if a change it depends on isn't archived or verified-on-main yet
#   4. assigns the card to you (assigning moves it to In Progress)
#   5. puts specs and every repo the change touches on feat/<id>
#   6. records the active feature and PRD in .factory/
# The last line it prints is the change id alone; the skill reads it.
# -----------------------------------------------------------------------------
set -euo pipefail
issue=${1:?issue number}
issue=${issue#\#}
. "$(dirname "$0")/lib.sh"
guard_factory

# 1. Only factory cards.
id=$(change_of "$issue")
[ -n "$id" ] || die "specs#$issue is not a factory card (no App-created change: label)"

# 2. Unassigned, or already yours.
mine=$(me)
assignees() { gh issue view "$issue" -R "$ORG/specs" --json assignees -q '[.assignees[].login] | join(",")'; }
who=$(assignees)
[ -z "$who" ] || [ "$who" = "$mine" ] || die "specs#$issue is assigned to $who — they must unassign first"

# 3. Dependencies. QA enforces the same rule on GitHub; checking here just fails earlier.
git -C repos/specs fetch -q --prune origin
meta=$(git -C repos/specs show "origin/main:openspec/changes/$id/.openspec.yaml")   # the change as merged on main
for dep in $(yq '.["x-depends-on"] // [] | .[]' <<<"$meta"); do
  # Archived change folders are named <date>-<id>.
  git -C repos/specs ls-tree -d --name-only origin/main openspec/changes/archive/ | grep -q -- "-$dep\$" && continue
  dep_issue=$(issue_of "$dep")
  { [ -n "$dep_issue" ] && verified "$dep_issue"; } || die "Blocked: $id depends on $dep, which isn't verified-on-main yet"
done

# 4. Claim the card. Two people can claim it at the same moment, so re-read the assignees and back off if it isn't just you.
gh issue edit "$issue" -R "$ORG/specs" --add-assignee @me >/dev/null
who=$(assignees)
if [ "$who" != "$mine" ]; then
  gh issue edit "$issue" -R "$ORG/specs" --remove-assignee @me >/dev/null
  die "Someone took specs#$issue at the same moment ($who) — agree who keeps it"
fi

# 5. Branches. If feat/<id> is on GitHub (someone, maybe you on another machine, started it), use that.
#    Otherwise start it from the default branch. If a local feat/<id> is left over and its PR already merged,
#    delete it first so the new work starts fresh.
branch="feat/$id"
for repo in specs $(yq '.["x-repos"][]' <<<"$meta"); do
  dir=$(dir_of "$repo")
  git -C "$dir" fetch -q --prune origin
  is_clean "$dir" || die "$repo has uncommitted changes — commit them first"
  origin_default=$(default_ref "$dir")
  if git -C "$dir" rev-parse -q --verify "origin/$branch" >/dev/null; then
    git -C "$dir" switch -q "$branch" 2>/dev/null || git -C "$dir" switch -q -c "$branch" --track "origin/$branch"
  else
    if git -C "$dir" rev-parse -q --verify "$branch" >/dev/null && \
       [ -n "$(gh pr list -R "$ORG/$repo" --head "$branch" --state merged --json number -q '.[0].number // empty' 2>/dev/null)" ]; then
      git -C "$dir" switch -q "${origin_default#origin/}"
      git -C "$dir" branch -q -D "$branch"
      echo "  $repo: old $branch was merged; starting fresh from main"
    fi
    git -C "$dir" switch -q "$branch" 2>/dev/null || git -C "$dir" switch -q -c "$branch" "$origin_default"
  fi
done

# 6. Record what's active on this machine (checkpoint, resume, verify and the Stop hook read these).
mkdir -p .factory
echo "$id" > .factory/active-feature
yq '.["x-prd"] // ""' <<<"$meta" > .factory/active-prd
./scripts/history.sh log "$id" 5 "picked up specs#$issue" || true
echo "$id"
