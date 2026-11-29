#!/usr/bin/env bash
# usage: history.sh log <change-or-prd> <stage> "<event>" | show [<prd>] — a journal on this machine only; no gate reads it
set -euo pipefail; . "$(dirname "$0")/lib.sh"; mkdir -p .factory/history
case "${1:-}" in
  log)  id=$2; stage=$3; event=$4
        prd=$(yq '.["x-prd"] // ""' "repos/specs/openspec/changes/$id/.openspec.yaml" 2>/dev/null || true)
        if [ -z "$prd" ]; then                       # archived or not yet created: find the PRD whose plan lists it
          f=$(grep -lE "^[[:space:]]*- id: ${id}[[:space:]]*$" repos/specs/briefs/*/plan.yaml 2>/dev/null | head -1 || true)
          [ -z "$f" ] || prd=$(basename "$(dirname "$f")")
        fi
        if [ -z "$prd" ]; then prd=$id; echo "$prd" > .factory/active-prd; fi      # a PRD-level event names the active PRD
        jq -cn --arg t "$(date -u +%FT%TZ)" --arg prd "$prd" --arg ch "$id" --argjson st "$stage" --arg ev "$event" \
          '{t:$t, prd:$prd, change:$ch, stage:$st, event:$ev}' >> ".factory/history/$prd.jsonl" ;;
  show) prd=${2:-$(cat .factory/active-prd 2>/dev/null || true)}
        jq -r '"\(.t)  stage \(.stage)  \(.change)  \(.event)"' ".factory/history/$prd.jsonl" 2>/dev/null \
          || echo "No local history for '$prd' here; the issue timeline on GitHub is the shared record" ;;
  *) echo "usage: history.sh log <id> <stage> <event> | show [prd]"; exit 1 ;;
esac
