#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# scripts/open-spec-pr.sh: commit a PRD's spec work on spec/<prd> and open (or update) its PR in specs.
#
# usage: ./scripts/open-spec-pr.sh <prd-id>        (run by /factory:spec-pr)
#
# When the spec PR merges, the App creates one card per change listed in the plan.
# -----------------------------------------------------------------------------
set -euo pipefail
prd=${1:?prd id}
. "$(dirname "$0")/lib.sh"
guard_factory

branch="spec/$prd"
specs=repos/specs

# 1. The same checks CI runs in specs' validate workflow.
./repos/specs/scripts/spec-check.sh "$prd" || die "Spec checks failed — fix with /factory:spec-plan"

# 2. Commit the PRD's brief, plan and changes. Refuse if anything else in specs is uncommitted.
[ "$(git -C "$specs" branch --show-current)" = "$branch" ] || die "specs is not on $branch"
git -C "$specs" add -A "briefs/$prd" openspec/changes
git -C "$specs" diff --cached --quiet || git -C "$specs" commit -q -m "spec($prd): brief, PRD, plan and changes"
is_clean "$specs" || die "specs has other uncommitted changes"
git -C "$specs" push -q -u origin "$branch"

# 3. The push updates an existing PR; otherwise open one. Its body lists the changes in plan order.
changes=$(yq '.changes[] | "- " + .id + ": " + .goal' "repos/specs/briefs/$prd/plan.yaml")
if url=$(gh pr view "$branch" -R "$ORG/specs" --json url,state -q 'select(.state == "OPEN").url' 2>/dev/null) && [ -n "$url" ]; then
  echo "updated $url"
else
  body=$(printf 'PRD: `briefs/%s/prd.md` · order of record: `briefs/%s/plan.yaml`\n\nChanges in order:\n%s\n' "$prd" "$prd" "$changes")
  url=$(gh pr create -R "$ORG/specs" --head "$branch" --base main --title "spec: $prd" --body "$body")
  echo "opened $url"
fi
./scripts/history.sh log "$prd" 3 "spec PR: $url"
