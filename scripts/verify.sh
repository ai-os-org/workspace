#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# scripts/verify.sh: run locally what QA will run on GitHub, so problems show up before a QA run.
#
# usage: ./scripts/verify.sh <change-id>        (run by /factory:feature-verify; allow at least 30 minutes)
#
#   1. puts every repo the change doesn't touch on its up-to-date default branch, as QA uses them
#   2. checks compose.yaml against the allow-list (compose_ok in lib.sh)
#   3. runs the unit tests of every touched service and frontend (scripts/test.sh)
#   4. starts the whole stack, runs the e2e suite, and checks that every spec scenario has a passing test
#   5. writes the result to .factory/verify/<id>.json and prints it
#      (open-prs.sh and the Stop hook read it; the logs are in .factory/logs/)
#
# Advisory only: QA on GitHub is the gate. exit: 0 passed, 1 failed.
# No `set -e`: every step runs, and the report records what failed.
# -----------------------------------------------------------------------------
set -uo pipefail
id=${1:?change id}
. "$(dirname "$0")/lib.sh"
mkdir -p .factory/verify .factory/logs .factory/e2e

# A compose project name unique to this checkout, so two workspaces on one machine don't share containers.
COMPOSE_PROJECT_NAME="aios-$(printf %s "$ROOT" | cksum | cut -d' ' -f1)"
export COMPOSE_PROJECT_NAME

change_dir="repos/specs/openspec/changes/$id"
touched=$(change_repos "$id")
ok=true    # set to false by any failure. `$ok` then runs as the command `true` or `false`
notes=""   # differences from what QA will see, for the report

# 1. Untouched repos at their default branch. If one can't be switched (local changes), note that and go on.
for repo in $(repos); do
  grep -qx "$repo" <<<"$touched" && continue
  [ "$repo" = workspace ] && continue
  git -C "repos/$repo" fetch -q origin
  origin_default=$(default_ref "repos/$repo")
  { is_clean "repos/$repo" \
      && git -C "repos/$repo" switch -q "${origin_default#origin/}" \
      && git -C "repos/$repo" merge -q --ff-only "$origin_default"; } \
    || notes="$notes$repo is not clean at $origin_default, so this run differs from QA; "
done

# 2. The stack definition must stay inside the allow-list; QA refuses it otherwise.
compose_ok || die "compose.yaml uses a setting outside the allow-list (compose_ok in lib.sh)"

# 3. Unit tests, one log per repo. specs, workspace and e2e-tests have none.
unit='[]'   # JSON list of {repo, unit: passed|failed}
for repo in $touched; do
  case "$repo" in specs|workspace|e2e-tests) continue ;; esac
  if ./scripts/test.sh "$repo" >".factory/logs/$repo-unit.log" 2>&1; then result=passed; else result=failed; ok=false; fi
  unit=$(jq -c --arg r "$repo" --arg s "$result" '. + [{repo:$r, unit:$s}]' <<<"$unit")
done

# 4. The stack, the e2e suite (its results land in .factory/e2e/), the scenario check, then tear it all down.
rm -f .factory/e2e/results.json
docker compose up --build --wait --wait-timeout 300 >.factory/logs/compose.log 2>&1 || ok=false
docker compose --profile e2e run --rm --build -v "$ROOT/.factory/e2e:/out" e2e >.factory/logs/e2e.log 2>&1 || ok=false
./scripts/scenario-check.sh "$id" "$change_dir" .factory/e2e/results.json >.factory/logs/scenarios.log 2>&1 || ok=false
docker compose logs --no-color >>.factory/logs/compose.log 2>&1
docker compose --profile e2e down -v >/dev/null 2>&1

# 5. The report.
status=$($ok && echo passed || echo failed)
jq -n --arg id "$id" --argjson unit "$unit" --arg st "$status" --arg at "$(date -u +%FT%TZ)" --arg notes "$notes" \
  '{change:$id, status:$st, unit:$unit, at:$at, notes:$notes,
    logs:[".factory/logs/compose.log", ".factory/logs/e2e.log", ".factory/logs/scenarios.log"], report:".factory/e2e/html"}' \
  > ".factory/verify/$id.json"
./scripts/history.sh log "$id" 7 "local verify $status" || true
cat ".factory/verify/$id.json"
$ok
