#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# scripts/request-qa.sh: start one qa-e2e run (from main) for a change, and record its run id.
#
# usage: ./scripts/request-qa.sh <change-id> [--main] [--revert]
#        (run by /factory:feature-qa, /factory:feature-merge and /factory:feature-revert)
#   (default)  test the open feat/<id> PR heads; every PR must be green first
#   --main     test main after the PRs merged
#   --revert   the same, for the revert/<id> PRs
#
# The run's id goes to .factory/qa-run, and qa-result.sh waits for it.
# -----------------------------------------------------------------------------
set -euo pipefail
id=${1:?change id}
shift
. "$(dirname "$0")/lib.sh"
guard_factory
parse_qa_flags "$@"   # sets mode and revert

issue=$(issue_of "$id")
[ -n "$issue" ] || die "No App-created card for $id"

# QA tests PR heads only when each PR's required checks are green (the workflow checks this too).
if [ "$mode" = pr ]; then
  status_arg=""
  if $revert; then status_arg=revert; fi
  ./scripts/feature-status.sh "$id" "$status_arg" || die "PRs are not all green — QA not requested"
fi

title=$(qa_title "$mode" "$revert" "$issue")

# runs: the ids of recent qa-e2e runs on main with this title, as a JSON array.
runs() {
  gh run list -R "$ORG/workspace" -w qa-e2e.yml -b main -L 30 --json databaseId,displayTitle \
    -q "[.[] | select(.displayTitle == \"$title\") | .databaseId]"
}

# `gh workflow run` doesn't say which run it started. So note the newest matching run before starting, then
# poll for a newer one (for up to about a minute).
before=$(runs | jq 'max // 0')
gh workflow run qa-e2e.yml -R "$ORG/workspace" --ref main -f issue="$issue" -f mode="$mode" -f revert="$revert"
run=""
for _ in $(seq 1 30); do
  run=$(runs | jq -r --argjson b "$before" '[.[] | select(. > $b)] | max // empty')
  [ -n "$run" ] && break
  sleep 2
done

mkdir -p .factory
[ -z "$run" ] || echo "$run" > .factory/qa-run
./scripts/history.sh log "$id" "$(qa_stage "$mode")" "$title requested ${run:-}" || true
echo "$title started${run:+: https://github.com/$ORG/workspace/actions/runs/$run}"
