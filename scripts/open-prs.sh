#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# scripts/open-prs.sh: push feat/<id> in every repo the change touches, and open (or update) one PR per repo.
#
# usage: ./scripts/open-prs.sh <change-id> [--agent claude|codex] [--anyway]      (run by /factory:feature-pr)
#   --agent   which agent did the work (written into the PR body)
#   --anyway  open the PRs even though local verify hasn't passed
#
# exit: 0 done · 1 a repo isn't ready (uncommitted changes, no card) · 4 local verify hasn't passed (use --anyway)
# -----------------------------------------------------------------------------
set -euo pipefail
id=${1:?change id}
shift
agent=unknown
anyway=false
while [ $# -gt 0 ]; do
  case "$1" in
    --agent)  agent=${2:-unknown}; shift 2 ;;
    --anyway) anyway=true; shift ;;
    *)        shift ;;   # ignore anything else
  esac
done
. "$(dirname "$0")/lib.sh"
guard_factory

branch="feat/$id"
report=.factory/verify/$id.json   # written by verify.sh

issue=$(issue_of "$id")
[ -n "$issue" ] || die "No App-created card for $id"

# Local verify is only advisory, but a PR that's red in QA costs a full rebuild, so ask for --anyway first.
if [ "$(jq -r .status "$report" 2>/dev/null)" != passed ] && ! $anyway; then
  echo "WARNING: local verify hasn't passed for $id. QA decides, but a red QA run costs a full rebuild."
  die "Re-run with --anyway to open the PRs now." 4
fi

for repo in $(change_repos "$id"); do
  dir=$(dir_of "$repo")
  if [ "$(git -C "$dir" branch --show-current)" != "$branch" ]; then
    echo "skip  $repo (not on $branch)"
    continue
  fi
  is_clean "$dir" || die "$repo has uncommitted changes — commit them first"

  # Nothing to propose if the branch has no changes compared with the default branch.
  git -C "$dir" fetch -q origin
  if git -C "$dir" diff --quiet origin/HEAD...HEAD; then
    echo "skip  $repo (no changes)"
    continue
  fi

  # The push updates an existing PR; otherwise open one.
  git -C "$dir" push -q -u origin "$branch"
  if url=$(gh pr view "$branch" -R "$ORG/$repo" --json url,state -q 'select(.state == "OPEN").url' 2>/dev/null) && [ -n "$url" ]; then
    echo "update $url"
  else
    verify_note=$(jq -r '.status + " at " + .at' "$report" 2>/dev/null || echo 'not run')
    gh pr create -R "$ORG/$repo" --head "$branch" --title "feat($id): $repo" \
      --body "Refs $ORG/specs#$issue (change \`$id\`). Implemented with: $agent. Local verify: $verify_note."
  fi
done
./scripts/history.sh log "$id" 8 "PRs opened or updated" || true
echo "Next: /factory:feature-qa"
