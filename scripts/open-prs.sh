#!/usr/bin/env bash
# usage: ./scripts/open-prs.sh <change-id> [--agent claude|codex] [--anyway]   (run by /factory:feature-pr)
set -euo pipefail; id=${1:?change id}; shift; agent=unknown; anyway=false
while [ $# -gt 0 ]; do case "$1" in --agent) agent=${2:-unknown}; shift 2 ;; --anyway) anyway=true; shift ;; *) shift ;; esac; done
. "$(dirname "$0")/lib.sh"; guard_factory; br="feat/$id"; rep=.factory/verify/$id.json
issue=$(issue_of "$id"); [ -n "$issue" ] || { echo "No App-created card for $id"; exit 1; }
if [ "$(jq -r .status "$rep" 2>/dev/null)" != passed ] && ! $anyway; then
  echo "WARNING: local verify hasn't passed for $id. QA decides, but a red QA run costs a full rebuild."
  echo "Re-run with --anyway to open the PRs now."; exit 4; fi
for r in $(yq '.["x-repos"][]' "repos/specs/openspec/changes/$id/.openspec.yaml"); do
  d=$(dir_of "$r"); [ "$(git -C "$d" branch --show-current)" = "$br" ] || { echo "skip  $r (not on $br)"; continue; }
  [ -z "$(git -C "$d" status --porcelain)" ] || { echo "$r has uncommitted changes — commit them first"; exit 1; }
  git -C "$d" fetch -q origin
  git -C "$d" diff --quiet origin/HEAD...HEAD && { echo "skip  $r (no changes)"; continue; }
  git -C "$d" push -q -u origin "$br"
  if url=$(gh pr view "$br" -R "$ORG/$r" --json url,state -q 'select(.state == "OPEN").url' 2>/dev/null) && [ -n "$url" ]; then echo "update $url"
  else gh pr create -R "$ORG/$r" --head "$br" --title "feat($id): $r" \
         --body "Refs $ORG/specs#$issue (change \`$id\`). Implemented with: $agent. Local verify: $(jq -r '.status + " at " + .at' "$rep" 2>/dev/null || echo 'not run')."
  fi
done
./scripts/history.sh log "$id" 8 "PRs opened or updated" || true
echo "Next: /factory:feature-qa"
