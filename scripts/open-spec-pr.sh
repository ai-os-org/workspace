#!/usr/bin/env bash
# usage: ./scripts/open-spec-pr.sh <prd-id>   (run by /factory:spec-pr)
set -euo pipefail; prd=${1:?prd id}; . "$(dirname "$0")/lib.sh"; guard_factory; br="spec/$prd"
./repos/specs/scripts/spec-check.sh "$prd" || { echo "Spec checks failed — fix with /factory:spec-plan"; exit 1; }
[ "$(git -C repos/specs branch --show-current)" = "$br" ] || { echo "specs is not on $br"; exit 1; }
git -C repos/specs add -A "briefs/$prd" openspec/changes
git -C repos/specs diff --cached --quiet || git -C repos/specs commit -q -m "spec($prd): brief, PRD, plan and changes"
[ -z "$(git -C repos/specs status --porcelain)" ] || { echo "specs has other uncommitted changes"; exit 1; }
git -C repos/specs push -q -u origin "$br"
list=$(yq '.changes[] | "- " + .id + ": " + .goal' "repos/specs/briefs/$prd/plan.yaml")
if url=$(gh pr view "$br" -R "$ORG/specs" --json url,state -q 'select(.state == "OPEN").url' 2>/dev/null) && [ -n "$url" ]; then echo "updated $url"
else url=$(gh pr create -R "$ORG/specs" --head "$br" --base main --title "spec: $prd" \
       --body "$(printf 'PRD: `briefs/%s/prd.md` · order of record: `briefs/%s/plan.yaml`\n\nChanges in order:\n%s\n' "$prd" "$prd" "$list")")
     echo "opened $url"; fi
./scripts/history.sh log "$prd" 3 "spec PR: $url"
