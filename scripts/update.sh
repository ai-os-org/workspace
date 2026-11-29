#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# scripts/update.sh: bring this machine up to date with GitHub.
#
# usage: ./scripts/update.sh        (run by /factory:update, at the start and at the end of every session)
#
#   1. workspace first. If that brings new scripts, the new update.sh does the rest (it re-runs itself with --rest)
#   2. specs and every repo in the catalog, in merge order:
#      - clones repos the catalog gained
#      - fast-forwards each default branch, whether or not it's checked out
#      - on a feature branch whose PR merged as-is: switches to the default branch and deletes the feature branch
#   3. local factory state: clears the active feature once its card is closed, and checks the OpenSpec version
#
# It never discards, stashes, rebases or force-updates local work. When it can't safely do something, it says so on
# a "keep" line.
# No `set -e`: one repo's problem must not stop the others from updating.
# -----------------------------------------------------------------------------
set -uo pipefail
. "$(dirname "$0")/lib.sh"
mkdir -p .factory

# --- 1. workspace -------------------------------------------------------------
if [ "${1:-}" != --rest ]; then
  before=$(git rev-parse HEAD)
  git fetch -q --prune origin || die "STOP  offline — can't reach GitHub"
  current=$(git branch --show-current)
  if [ "$current" != main ]; then
    echo "keep  workspace (on $current, not main)"
  elif ! git merge -q --ff-only origin/main 2>/dev/null; then
    echo "keep  workspace (local changes or commits block a fast-forward to origin/main)"
  elif [ "$(git rev-parse HEAD)" != "$before" ]; then
    echo "pull  workspace  $(git rev-parse --short "$before")..$(git rev-parse --short HEAD)"
    git diff --quiet "$before" HEAD -- bootstrap.sh .agents .claude/skills .codex \
      || echo "note  agent setup changed — run ./bootstrap.sh, then restart your agent"
    # The scripts may have changed. Hand over to the new version of this script for the remaining steps.
    exec "$ROOT/scripts/update.sh" --rest
  else
    echo "ok    workspace"
  fi
fi

# --- 2. specs and every other repo, in merge order ----------------------------
# update_repo <repo>: clone it if it's missing; otherwise bring it up to date without touching local work.
update_repo() {
  local repo=$1 dir origin_default main current behind merged hint
  dir=$(dir_of "$repo")
  if [ ! -d "$dir/.git" ]; then
    gh repo clone "$ORG/$repo" "$dir" -- --quiet && echo "new   $repo"
    return
  fi
  git -C "$dir" fetch -q --prune origin || { echo "keep  $repo (fetch failed)"; return; }
  origin_default=$(default_ref "$dir" 2>/dev/null) || { echo "keep  $repo (no origin/HEAD)"; return; }
  main=${origin_default#origin/}
  current=$(git -C "$dir" branch --show-current)

  # On another branch: leave it checked out, but update the default branch alongside it.
  if [ -n "$current" ] && [ "$current" != "$main" ]; then
    # Fast-forward the local default branch without checking it out (it fails harmlessly if that isn't a fast-forward).
    git -C "$dir" fetch -q origin "$main:$main" 2>/dev/null || true

    # Did this branch merge as-is? The tree must be clean, and the merged PR's head must be HEAD or contain it.
    # Then nothing local would be lost: switch to the default branch and delete this one.
    if is_clean "$dir" && { merged=$(merged_head "$repo" "$current"); [ -n "$merged" ]; } \
       && { [ "$(git -C "$dir" rev-parse HEAD)" = "$merged" ] || git -C "$dir" merge-base --is-ancestor HEAD "$merged" 2>/dev/null; }; then
      git -C "$dir" switch -q "$main" && git -C "$dir" merge -q --ff-only "$origin_default" && git -C "$dir" branch -q -D "$current"
      echo "clean $repo  ($current merged; now on $main)"
      return
    fi

    # Still in use: just say how far behind the default branch it is.
    behind=$(git -C "$dir" rev-list --count "HEAD..$origin_default")
    if [ "$behind" -gt 0 ]; then
      hint=""
      [[ $current == feat/* ]] && hint=' — /factory:feature-sync'
      echo "keep  $repo  (on $current, $behind behind $main$hint)"
    else
      echo "keep  $repo  (on $current)"
    fi
    return
  fi

  # On the default branch (or detached): fast-forward it if that's possible.
  [ -n "$current" ] || { echo "keep  $repo (detached HEAD)"; return; }
  if [ "$(git -C "$dir" rev-parse HEAD)" = "$(git -C "$dir" rev-parse "$origin_default")" ]; then
    echo "ok    $repo"
  elif git -C "$dir" merge -q --ff-only "$origin_default" 2>/dev/null; then
    echo "pull  $repo"
  else
    echo "keep  $repo (local changes or commits on $main block a fast-forward)"
  fi
}
for repo in specs $(repos); do
  [ "$repo" = workspace ] || update_repo "$repo"
done

# --- 3. local factory state ---------------------------------------------------
# The active feature is finished once its card is closed (the archive PR merged).
if feature=$(cat .factory/active-feature 2>/dev/null) && [ -n "$feature" ]; then
  issue=$(issue_of "$feature")
  if [ -n "$issue" ] && [ "$(gh issue view "$issue" -R "$ORG/specs" --json state -q .state)" = CLOSED ]; then
    rm -f .factory/active-feature
    echo "note  $feature is done (specs#$issue closed) — cleared the active feature"
  else
    echo "note  active feature: $feature${issue:+ (specs#$issue)}"
  fi
fi

# The OpenSpec version pinned in bootstrap.sh: the line there that starts with the OPENSPEC assignment.
pin=$(sed -n 's/^OPENSPEC=\([0-9.]*\).*/\1/p' bootstrap.sh | head -1)
[ "$(openspec --version 2>/dev/null)" = "$pin" ] || echo "note  OpenSpec is not $pin — run ./bootstrap.sh"

make -s index 2>/dev/null || echo "note  couldn't refresh REPOS.md from the org index"
echo "Up to date. Lines marked 'keep' were left alone on purpose."
