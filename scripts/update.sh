#!/usr/bin/env bash
# usage: ./scripts/update.sh   (run by /factory:update — at the start and at the end of a session)
# Brings this machine up to date with GitHub: workspace first, then specs and every repo in the catalog.
# - fast-forwards each default branch, checked out or not
# - clones repos the catalog gained
# - leaves merged feature branches for the default branch and deletes them locally
# Never discards, stashes, rebases or force-updates local work: anything it can't do safely, it reports.
set -uo pipefail; . "$(dirname "$0")/lib.sh"; mkdir -p .factory

# 1. workspace first: the scripts may change, and then the new version must do the rest
if [ "${1:-}" != --rest ]; then
  before=$(git rev-parse HEAD)
  if ! git fetch -q --prune origin; then echo "STOP  offline — can't reach GitHub"; exit 1; fi
  if [ "$(git branch --show-current)" != main ]; then echo "keep  workspace (on $(git branch --show-current), not main)"
  elif ! git merge -q --ff-only origin/main 2>/dev/null; then echo "keep  workspace (local changes or commits block a fast-forward to origin/main)"
  elif [ "$(git rev-parse HEAD)" != "$before" ]; then
    echo "pull  workspace  $(git rev-parse --short "$before")..$(git rev-parse --short HEAD)"
    git diff --quiet "$before" HEAD -- bootstrap.sh .agents .claude/skills .codex || echo "note  agent setup changed — run ./bootstrap.sh, then restart your agent"
    exec "$ROOT/scripts/update.sh" --rest
  else echo "ok    workspace"; fi
fi

# 2. specs and every other repo, in merge order
merged_tip() { gh pr list -R "$ORG/$1" --head "$2" --state merged --json headRefOid -q '.[0].headRefOid // empty' 2>/dev/null; }
update() {   # update <repo>
  local r=$1 d def main cur behind mh; d=$(dir_of "$r")
  if [ ! -d "$d/.git" ]; then gh repo clone "$ORG/$r" "$d" -- --quiet && echo "new   $r"; return; fi
  git -C "$d" fetch -q --prune origin || { echo "keep  $r (fetch failed)"; return; }
  def=$(git -C "$d" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null) || { echo "keep  $r (no origin/HEAD)"; return; }
  main=${def#origin/}; cur=$(git -C "$d" branch --show-current)
  if [ -n "$cur" ] && [ "$cur" != "$main" ]; then       # on a branch: ff the default branch without checking it out
    git -C "$d" fetch -q origin "$main:$main" 2>/dev/null || true
    if [ -z "$(git -C "$d" status --porcelain)" ] && { mh=$(merged_tip "$r" "$cur"); [ -n "$mh" ]; } \
       && { [ "$(git -C "$d" rev-parse HEAD)" = "$mh" ] || git -C "$d" merge-base --is-ancestor HEAD "$mh" 2>/dev/null; }; then
      git -C "$d" switch -q "$main" && git -C "$d" merge -q --ff-only "$def" && git -C "$d" branch -q -D "$cur"
      echo "clean $r  ($cur merged; now on $main)"; return
    fi
    behind=$(git -C "$d" rev-list --count "HEAD..$def")
    if [ "$behind" -gt 0 ]; then echo "keep  $r  (on $cur, $behind behind $main$([[ $cur == feat/* ]] && echo ' — /factory:feature-sync'))"
    else echo "keep  $r  (on $cur)"; fi
    return
  fi
  [ -n "$cur" ] || { echo "keep  $r (detached HEAD)"; return; }
  if [ "$(git -C "$d" rev-parse HEAD)" = "$(git -C "$d" rev-parse "$def")" ]; then echo "ok    $r"
  elif git -C "$d" merge -q --ff-only "$def" 2>/dev/null; then echo "pull  $r"
  else echo "keep  $r (local changes or commits on $main block a fast-forward)"; fi
}
for r in specs $(repos); do [ "$r" = workspace ] || update "$r"; done

# 3. local factory state
if id=$(cat .factory/active-feature 2>/dev/null) && [ -n "$id" ]; then
  n=$(issue_of "$id")
  if [ -n "$n" ] && [ "$(gh issue view "$n" -R "$ORG/specs" --json state -q .state)" = CLOSED ]; then
    rm -f .factory/active-feature; echo "note  $id is done (specs#$n closed) — cleared the active feature"
  else echo "note  active feature: $id${n:+ (specs#$n)}"; fi
fi
pin=$(sed -n 's/.*OPENSPEC=\([0-9.]*\).*/\1/p' bootstrap.sh | head -1)
[ "$(openspec --version 2>/dev/null)" = "$pin" ] || echo "note  OpenSpec is not $pin — run ./bootstrap.sh"
make -s index 2>/dev/null || echo "note  couldn't refresh REPOS.md from the org index"
echo "Up to date. Lines marked 'keep' were left alone on purpose."
