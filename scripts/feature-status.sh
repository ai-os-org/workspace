#!/usr/bin/env bash
# usage: feature-status.sh <change-id> [revert] — exit 0 all green, 1 something red, 2 pending (also run by qa-e2e.yml)
# Judges each open PR's required checks except factory/qa. "No checks reported yet" counts as pending.
set -uo pipefail; id=${1:?change id}; head=feat/$id; [ "${2:-}" = revert ] && head=revert/$id
. "$(dirname "$0")/lib.sh"; red=0; pend=0; found=0
for r in $(repos); do
  pr=$(gh pr list -R "$ORG/$r" --head "$head" --state open --json number,headRepositoryOwner \
       -q ".[] | select(.headRepositoryOwner.login == \"$ORG\") | .number" | head -1)
  [ -n "$pr" ] || continue; found=$((found+1))
  b=$(gh pr checks "$pr" -R "$ORG/$r" --required --json name,bucket 2>/dev/null | jq -r '[.[] | select(.name != "factory/qa") | .bucket]
      | if length == 0 then "pending" elif any(. == "fail" or . == "cancel") then "fail" elif any(. == "pending") then "pending" else "pass" end' 2>/dev/null)
  case "${b:-pending}" in pass) echo "green    $r#$pr" ;; pending) echo "PENDING  $r#$pr"; pend=1 ;; *) echo "RED      $r#$pr"; red=1 ;; esac
done
[ "$found" -gt 0 ] || { echo "No open PRs on $head"; exit 1; }
[ "$red" = 0 ] || exit 1; [ "$pend" = 0 ] || exit 2; echo "All green"
