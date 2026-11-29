#!/usr/bin/env bash
# usage: scenario-check.sh <change-id> <change-dir> <playwright-results.json>
set -euo pipefail; id=$1; dir=$2; res=$3
want=$(find "$dir/specs" -name spec.md -exec grep -h '^#### Scenario:' {} + 2>/dev/null | sed 's/^#### Scenario:[[:space:]]*//' \
       | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+|-+$//g' | sort -u)
[ -n "$want" ] || { echo "No scenarios found under $dir/specs"; exit 1; }
[ -s "$res" ] || { echo "No Playwright results at $res"; exit 1; }
passed=$(jq -r '[.. | objects | select(has("specs")) | .specs[]
          | select((.tests | length) > 0 and all(.tests[]; .status == "expected" or .status == "flaky"))
          | ((.tags // []) | map(if startswith("@") then . else "@" + . end)) + [.title | scan("@[^ ]+")] | .[]] | unique[]' "$res")
missing=0
for s in $want; do
  if grep -qx "@$id/$s" <<<"$passed"; then echo "ok       @$id/$s"; else echo "MISSING  @$id/$s (no passing test with this tag)"; missing=1; fi
done
exit $missing
