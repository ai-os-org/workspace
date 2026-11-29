#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# scripts/feature-status.sh: are a change's open PRs green?
#
# usage: ./scripts/feature-status.sh <change-id> [revert]
#        (run by /factory:feature-qa, by request-qa.sh, and by qa-e2e.yml before it tests anything)
#
# For every repo with an open PR from feat/<id> (or from revert/<id> when called with revert), it judges that PR's
# required checks, except factory/qa (QA's own result, which this decides whether to request).
#
# exit: 0 all green
#       1 a PR is red, or there are no open PRs
#       2 still pending ("no checks reported yet" counts as pending)
# No `set -e`: one repo's failed lookup must not hide the others.
# -----------------------------------------------------------------------------
set -uo pipefail
id=${1:?change id}
head=feat/$id
[ "${2:-}" = revert ] && head=revert/$id
. "$(dirname "$0")/lib.sh"

red=0
pending=0
found=0
for repo in $(repos); do
  pr=$(open_pr "$repo" "$head")
  [ -n "$pr" ] || continue
  found=$((found + 1))

  # One word per PR: "fail" if any check failed or was cancelled, "pending" if any is pending or none have
  # reported yet, otherwise "pass". If the lookup fails, the PR counts as pending.
  bucket=$(gh pr checks "$pr" -R "$ORG/$repo" --required --json name,bucket 2>/dev/null | jq -r '
      [.[] | select(.name != "factory/qa") | .bucket]
      | if length == 0 then "pending"
        elif any(. == "fail" or . == "cancel") then "fail"
        elif any(. == "pending") then "pending"
        else "pass" end' 2>/dev/null)

  case "${bucket:-pending}" in
    pass)    echo "green    $repo#$pr" ;;
    pending) echo "PENDING  $repo#$pr"; pending=1 ;;
    *)       echo "RED      $repo#$pr"; red=1 ;;
  esac
done

[ "$found" -gt 0 ] || die "No open PRs on $head"
[ "$red" = 0 ] || exit 1
[ "$pending" = 0 ] || exit 2
echo "All green"
