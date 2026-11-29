#!/usr/bin/env bash
# usage: ./scripts/verify.sh <change-id>   (run by /factory:feature-verify) — advisory: QA on GitHub is the gate
set -uo pipefail; id=${1:?change id}; . "$(dirname "$0")/lib.sh"; mkdir -p .factory/verify .factory/logs .factory/e2e
COMPOSE_PROJECT_NAME="aios-$(printf %s "$ROOT" | cksum | cut -d' ' -f1)"; export COMPOSE_PROJECT_NAME
dir="repos/specs/openspec/changes/$id"; touched=$(yq '.["x-repos"][]' "$dir/.openspec.yaml"); ok=true; notes=""
for r in $(repos); do          # untouched repos at their default branch, as QA will use them
  grep -qx "$r" <<<"$touched" && continue; [ "$r" = workspace ] && continue
  git -C "repos/$r" fetch -q origin; def=$(git -C "repos/$r" symbolic-ref --short refs/remotes/origin/HEAD)
  { [ -z "$(git -C "repos/$r" status --porcelain)" ] && git -C "repos/$r" switch -q "${def#origin/}" && git -C "repos/$r" merge -q --ff-only "$def"; } \
    || notes="$notes$r is not clean at $def, so this run differs from QA; "
done
compose_ok || { echo "compose.yaml uses a setting outside the allow-list (compose_ok in lib.sh)"; exit 1; }
unit='[]'
for r in $touched; do
  case "$r" in specs|workspace|e2e-tests) continue ;; esac
  if ./scripts/test.sh "$r" >".factory/logs/$r-unit.log" 2>&1; then s=passed; else s=failed; ok=false; fi
  unit=$(jq -c --arg r "$r" --arg s "$s" '. + [{repo:$r, unit:$s}]' <<<"$unit")
done
rm -f .factory/e2e/results.json
docker compose up --build --wait --wait-timeout 300 >.factory/logs/compose.log 2>&1 || ok=false
docker compose --profile e2e run --rm --build -v "$ROOT/.factory/e2e:/out" e2e >.factory/logs/e2e.log 2>&1 || ok=false
./scripts/scenario-check.sh "$id" "$dir" .factory/e2e/results.json >.factory/logs/scenarios.log 2>&1 || ok=false
docker compose logs --no-color >>.factory/logs/compose.log 2>&1
docker compose --profile e2e down -v >/dev/null 2>&1
st=$($ok && echo passed || echo failed)
jq -n --arg id "$id" --argjson unit "$unit" --arg st "$st" --arg at "$(date -u +%FT%TZ)" --arg notes "$notes" \
  '{change:$id, status:$st, unit:$unit, at:$at, notes:$notes,
    logs:[".factory/logs/compose.log", ".factory/logs/e2e.log", ".factory/logs/scenarios.log"], report:".factory/e2e/html"}' > ".factory/verify/$id.json"
./scripts/history.sh log "$id" 7 "local verify $st" || true
cat ".factory/verify/$id.json"; $ok
