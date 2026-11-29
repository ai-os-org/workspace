#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# scripts/history.sh: a local journal of factory events, per PRD.
#
# usage: ./scripts/history.sh log <change-or-prd> <stage> "<event>"   append an event
#        ./scripts/history.sh show [<prd>]                            print a PRD's events (default: the active PRD)
#
# Events are JSON lines in .factory/history/<prd>.jsonl: {t, prd, change, stage, event}.
# The journal stays on this machine and no gate reads it. The shared record is the issue timeline on GitHub.
# -----------------------------------------------------------------------------
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mkdir -p .factory/history

case "${1:-}" in
  log)
    id=$2
    stage=$3
    event=$4

    # Which PRD does this belong to? For an open change, its metadata says so.
    prd=$(yq '.["x-prd"] // ""' "repos/specs/openspec/changes/$id/.openspec.yaml" 2>/dev/null || true)
    # A change that's archived or not created yet: look for the PRD whose plan lists it.
    if [ -z "$prd" ]; then
      plan_file=$(grep -lE "^[[:space:]]*- id: ${id}[[:space:]]*$" repos/specs/briefs/*/plan.yaml 2>/dev/null | head -1 || true)
      [ -z "$plan_file" ] || prd=$(basename "$(dirname "$plan_file")")
    fi
    # Neither: the id is a PRD itself. A PRD-level event also makes it the active PRD on this machine.
    if [ -z "$prd" ]; then
      prd=$id
      echo "$prd" > .factory/active-prd
    fi

    jq -cn --arg t "$(date -u +%FT%TZ)" --arg prd "$prd" --arg ch "$id" --argjson st "$stage" --arg ev "$event" \
      '{t:$t, prd:$prd, change:$ch, stage:$st, event:$ev}' >> ".factory/history/$prd.jsonl"
    ;;

  show)
    prd=${2:-$(cat .factory/active-prd 2>/dev/null || true)}
    jq -r '"\(.t)  stage \(.stage)  \(.change)  \(.event)"' ".factory/history/$prd.jsonl" 2>/dev/null \
      || echo "No local history for '$prd' here; the issue timeline on GitHub is the shared record"
    ;;

  *)
    die "usage: history.sh log <id> <stage> <event> | show [prd]"
    ;;
esac
