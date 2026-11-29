#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# scripts/scenario-check.sh: does every spec scenario have a passing e2e test?
#
# usage: ./scripts/scenario-check.sh <change-id> <change-dir> <playwright-results.json>
#        (run by verify.sh locally, and by qa-e2e.yml in QA)
#
# Each "#### Scenario: <name>" in the change's delta specs (<change-dir>/specs/**/spec.md) needs a passing Playwright
# test tagged @<change-id>/<slug>. The slug is the name in lower case, with each run of other characters replaced by '-'.
#   "#### Scenario: User pings the API"  →  @<change-id>/user-pings-the-api
# A test passes when all its runs are "expected", or "flaky" (failed, then passed on retry).
#
# exit: 0 every scenario covered · 1 one is missing, or an input isn't there
# -----------------------------------------------------------------------------
set -euo pipefail
id=$1
change_dir=$2
results=$3

# The slugs of every scenario the change promises.
wanted=$(find "$change_dir/specs" -name spec.md -exec grep -h '^#### Scenario:' {} + 2>/dev/null \
  | sed 's/^#### Scenario:[[:space:]]*//' \
  | tr '[:upper:]' '[:lower:]' \
  | sed -E 's/[^a-z0-9]+/-/g; s/^-+|-+$//g' \
  | sort -u)
[ -n "$wanted" ] || { echo "No scenarios found under $change_dir/specs"; exit 1; }
[ -s "$results" ] || { echo "No Playwright results at $results"; exit 1; }

# The tags of every passing test. Playwright lists tags in .tags (with or without '@'); a tag can also be written
# into the test title as @tag.
passed=$(jq -r '[.. | objects | select(has("specs")) | .specs[]
          | select((.tests | length) > 0 and all(.tests[]; .status == "expected" or .status == "flaky"))
          | ((.tags // []) | map(if startswith("@") then . else "@" + . end)) + [.title | scan("@[^ ]+")] | .[]] | unique[]' "$results")

missing=0
for slug in $wanted; do
  if grep -qx "@$id/$slug" <<<"$passed"; then
    echo "ok       @$id/$slug"
  else
    echo "MISSING  @$id/$slug (no passing test with this tag)"
    missing=1
  fi
done
exit $missing
