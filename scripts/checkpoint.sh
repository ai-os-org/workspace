#!/usr/bin/env bash
# usage: ./scripts/checkpoint.sh "<one-line handoff note>"   (run by /factory:checkpoint)
# Commits and pushes all work in progress; the note is the commit message on the specs branch. Never force-pushes.
set -euo pipefail; note=${1:-no note}; . "$(dirname "$0")/lib.sh"; guard_factory
id=$(cat .factory/active-feature 2>/dev/null || true); prd=$(cat .factory/active-prd 2>/dev/null || true)
[ -n "$id$prd" ] || { echo "Nothing active on this machine"; exit 0; }
host=$(hostname -s); tag=${id:-$prd}
SECRET='(^|/)(\.env(\.(local|dev|prod|production|staging|test))?|[^/]*\.(pem|key|p12|pfx)|id_(rsa|ed25519|ecdsa)[^/]*|credentials(\.json)?)$'
save() {   # save <repo> <branch>
  local r=$1 br=$2 d base; d=$(dir_of "$r")
  [ "$(git -C "$d" branch --show-current)" = "$br" ] || { echo "skip    $r (not on $br)"; return 0; }
  git -C "$d" add -A
  if git -C "$d" diff --cached --name-only | grep -Eiq "$SECRET"; then
    git -C "$d" reset -q; echo "STOP    $r: a changed file looks like a secret — gitignore it, then re-run"; exit 1; fi
  if [ "$r" = specs ]; then git -C "$d" commit -q --allow-empty -m "wip($tag): $note [$host]"
  else git -C "$d" diff --cached --quiet || git -C "$d" commit -q -m "wip($tag): checkpoint [$host]"; fi
  git -C "$d" fetch -q origin
  if git -C "$d" rev-parse -q --verify "origin/$br" >/dev/null; then base="origin/$br"; else base=origin/HEAD; fi
  [ "$(git -C "$d" rev-list --count "$base..HEAD")" -gt 0 ] || { echo "skip    $r (nothing new)"; return 0; }
  gitleaks git --no-banner --log-opts="$base..HEAD" "$d" >/dev/null 2>&1 \
    || { echo "STOP    $r: gitleaks found a secret in the commits to push — remove it from history first"; exit 1; }
  git -C "$d" push -q -u origin "$br" \
    || { echo "STOP    $r: push rejected — another machine has newer work. Run /factory:resume here first."; exit 1; }
  echo "pushed  $r  $br  $(git -C "$d" rev-parse --short HEAD)"
}
if [ -z "$id" ]; then save specs "spec/$prd"; exit 0; fi
for r in specs $(yq '.["x-repos"][]' "repos/specs/openspec/changes/$id/.openspec.yaml"); do save "$r" "feat/$id"; done
./scripts/history.sh log "$id" 6 "checkpoint from $host"
