#!/usr/bin/env bash
# admin/org-setup.sh — one-time GitHub setup of ai-os-org (design "Bootstrap", steps 2–6). Idempotent; run by an org owner.
#   ./admin/org-setup.sh project                      # step 2: org Project + Status options; prints project_number
#   ./admin/org-setup.sh repos <src-dir>              # steps 3–6: create + push repos, settings, teams, labels
#   ./admin/org-setup.sh app <app-id> <client-id> <private-key.pem>   # after the App exists: environments, secrets, rulesets
# Env: VISIBILITY=public|private (default public: on the Free plan, rulesets and environments need public repos)
#      BYPASS_ADMINS=1  lets org admins merge PRs without the required approvals (solo setups only; never in a team)
set -euo pipefail
ORG=ai-os-org; VIS=${VISIBILITY:-public}; ACTIONS_APP=15368          # 15368 = GitHub Actions (source of the `ci`/`validate` checks)
REPOS=(specs workspace svc-payments svc-orders web-app e2e-tests .github)
CODE=(svc-payments svc-orders web-app e2e-tests)
say() { printf '\n== %s\n' "$*"; }
plan=$(gh api "orgs/$ORG" -q .plan.name)
if [ "$VIS" = private ] && [ "$plan" = free ]; then
  echo "WARNING: $ORG is on the Free plan: rulesets and environments are not enforced on private repos. Use VISIBILITY=public or upgrade."; fi

project() {
  say "org Project 'ai-os Delivery'"
  n=$(gh project list --owner "$ORG" --format json -q '.projects[] | select(.title == "ai-os Delivery") | .number' | head -1)
  [ -n "$n" ] || n=$(gh project create --owner "$ORG" --title "ai-os Delivery" --format json -q .number)
  fid=$(gh project field-list "$n" --owner "$ORG" --format json -q '.fields[] | select(.name == "Status") | .id')
  have=$(gh project field-list "$n" --owner "$ORG" --format json -q '[.fields[] | select(.name == "Status") | .options[].name] | join(",")')
  want="Todo,In Progress,QA,QA Failed,Ready to Merge,Done"
  if [ "$have" != "$want" ]; then
    gh api graphql -f query='mutation($f: ID!) { updateProjectV2Field(input: { fieldId: $f, singleSelectOptions: [
        { name: "Todo", color: GRAY, description: "Created by the factory App" },
        { name: "In Progress", color: BLUE, description: "Assigned; being implemented" },
        { name: "QA", color: PURPLE, description: "A QA run is testing the PR heads" },
        { name: "QA Failed", color: RED, description: "QA, or the run on main, failed" },
        { name: "Ready to Merge", color: GREEN, description: "factory/qa green on every PR head" },
        { name: "Done", color: GREEN, description: "Archived; issue closed" } ] }) { projectV2Field { ... on ProjectV2SingleSelectField { id } } } }' \
      -f f="$fid" >/dev/null
  fi
  echo "project_number: $n   (Status: $(gh project field-list "$n" --owner "$ORG" --format json -q '[.fields[] | select(.name == "Status") | .options[].name] | join(", ")'))"
  echo "MANUAL: in the Project's Workflows, turn on 'Item added to project → Todo' and 'Item closed → Done'."
}

repos() {
  src=${1:?dir holding the repo folders}
  say "teams"
  for t in architects product-leads platform qa; do
    gh api "orgs/$ORG/teams/$t" >/dev/null 2>&1 || gh api "orgs/$ORG/teams" -f name="$t" -f privacy=closed >/dev/null; echo "team $t"; done
  for r in "${REPOS[@]}"; do
    say "repo $r"
    if ! gh api "repos/$ORG/$r" >/dev/null 2>&1; then gh repo create "$ORG/$r" "--$VIS" --disable-wiki >/dev/null; echo "created ($VIS)"; fi
    d="$src/$r"
    if [ -d "$d/.git" ] && ! git -C "$d" ls-remote --exit-code origin main >/dev/null 2>&1; then
      git -C "$d" remote get-url origin >/dev/null 2>&1 || git -C "$d" remote add origin "git@github.com:$ORG/$r.git"
      git -C "$d" push -q -u origin main && echo "pushed main"
    fi
    gh api -X PATCH "repos/$ORG/$r" -F allow_squash_merge=true -F allow_merge_commit=false -F allow_rebase_merge=false \
      -F delete_branch_on_merge=true -F allow_auto_merge="$([ "$r" = specs ] && echo true || echo false)" \
      -F squash_merge_commit_title=PR_TITLE -F has_projects=false >/dev/null
    if [ "$VIS" = public ] || [ "$plan" != free ]; then
      gh api -X PATCH "repos/$ORG/$r" --input - >/dev/null <<<'{"security_and_analysis":{"secret_scanning":{"status":"enabled"},"secret_scanning_push_protection":{"status":"enabled"}}}' \
        && echo "secret scanning + push protection on" || echo "note: couldn't enable push protection (plan?)"
    fi
  done
  say "team access (code owners need write)"
  for r in "${REPOS[@]}"; do gh api -X PUT "orgs/$ORG/teams/platform/repos/$ORG/$r" -f permission=maintain >/dev/null; done
  for t in architects product-leads; do gh api -X PUT "orgs/$ORG/teams/$t/repos/$ORG/specs" -f permission=push >/dev/null; done
  gh api -X PUT "orgs/$ORG/teams/qa/repos/$ORG/e2e-tests" -f permission=push >/dev/null
  for r in svc-payments svc-orders web-app; do gh api -X PUT "orgs/$ORG/teams/architects/repos/$ORG/$r" -f permission=push >/dev/null; done
  say "labels on specs"
  gh label create feature -R "$ORG/specs" --color 1D76DB --description "A factory change card" --force >/dev/null
  gh label create verified-on-main -R "$ORG/specs" --color 0E8A16 --description "Set only by the factory App" --force >/dev/null
  n=$(yq '.project_number' "$src/specs/repos.yaml")
  gh project link "$n" --owner "$ORG" --repo "$ORG/specs" >/dev/null 2>&1 || true
  echo "MANUAL next: create the GitHub App (admin/README.md), then: ./admin/org-setup.sh app <app-id> <client-id> <key.pem>"
}

ruleset() {   # ruleset <repo> <name> <json-rules> [<json-bypass>]
  local r=$1 name=$2 rules=$3 bypass=${4:-[]} id body
  if [ "${BYPASS_ADMINS:-0}" = 1 ]; then bypass=$(jq -c '. + [{actor_id: 1, actor_type: "OrganizationAdmin", bypass_mode: "pull_request"}]' <<<"$bypass"); fi
  body=$(jq -n --arg n "$name" --argjson rules "$rules" --argjson b "$bypass" \
    '{name:$n, target:"branch", enforcement:"active", bypass_actors:$b, conditions:{ref_name:{include:["~DEFAULT_BRANCH"], exclude:[]}}, rules:$rules}')
  id=$(gh api "repos/$ORG/$r/rulesets" -q ".[] | select(.name == \"$name\") | .id" | head -1)
  if [ -n "$id" ]; then gh api -X PUT "repos/$ORG/$r/rulesets/$id" --input - <<<"$body" >/dev/null; echo "ruleset $r: updated"
  else gh api -X POST "repos/$ORG/$r/rulesets" --input - <<<"$body" >/dev/null; echo "ruleset $r: created"; fi
}
pr_rule() { jq -nc --argjson n "$1" --argjson co "$2" '{type:"pull_request", parameters:{required_approving_review_count:$n,
  require_code_owner_review:$co, dismiss_stale_reviews_on_push:false, require_last_push_approval:false,
  required_review_thread_resolution:false, allowed_merge_methods:["squash"]}}'; }
checks_rule() { jq -nc --argjson c "$1" '{type:"required_status_checks", parameters:{strict_required_status_checks_policy:false,
  do_not_enforce_on_create:true, required_status_checks:$c}}'; }

app() {
  app_id=${1:?app id}; client_id=${2:?client id}; key=${3:?private key .pem}
  [ -f "$key" ] || { echo "no key file $key"; exit 1; }
  gh api "orgs/$ORG/installations" -q ".installations[] | select(.app_id == $app_id) | .repository_selection" | grep -q all \
    || { echo "STOP: the App ($app_id) is not installed on all repositories of $ORG"; exit 1; }
  for r in specs workspace .github; do
    say "environment factory on $r (deployment branches: main only)"
    gh api -X PUT "repos/$ORG/$r/environments/factory" --input - >/dev/null \
      <<<'{"deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}}'
    gh api "repos/$ORG/$r/environments/factory/deployment-branch-policies" -q '.branch_policies[].name' | grep -qx main \
      || gh api -X POST "repos/$ORG/$r/environments/factory/deployment-branch-policies" -f name=main -f type=branch >/dev/null
    gh variable set FACTORY_APP_CLIENT_ID --env factory -R "$ORG/$r" --body "$client_id"
    gh secret set FACTORY_APP_KEY --env factory -R "$ORG/$r" < "$key"
  done
  say "rulesets"
  base='[{"type":"deletion"},{"type":"non_fast_forward"}]'
  ruleset specs main "$(jq -c --argjson p "$(pr_rule 1 true)" --argjson c "$(checks_rule "[{\"context\":\"validate\",\"integration_id\":$ACTIONS_APP}]")" '. + [$p, $c]' <<<"$base")"
  ruleset workspace main "$(jq -c --argjson p "$(pr_rule 1 true)" '. + [$p]' <<<"$base")"
  qa="[{\"context\":\"ci\",\"integration_id\":$ACTIONS_APP},{\"context\":\"factory/qa\",\"integration_id\":$app_id}]"
  for r in "${CODE[@]}"; do
    n=0; co=false; [ "$r" = e2e-tests ] && { n=1; co=true; }          # tests that lie: QA reviews e2e-tests
    ruleset "$r" main "$(jq -c --argjson p "$(pr_rule $n $co)" --argjson c "$(checks_rule "$qa")" '. + [$p, $c]' <<<"$base")"
  done
  ruleset .github main "$(jq -c --argjson p "$(pr_rule 0 false)" '. + [$p]' <<<"$base")" \
    "[{\"actor_id\":$app_id,\"actor_type\":\"Integration\",\"bypass_mode\":\"always\"}]"
  say "first runs"
  gh workflow run repo-index.yml -R "$ORG/.github" && echo "repo-index started (check it: gh run list -R $ORG/.github)"
  echo "Then: clone workspace as ~/ai-os, ./bootstrap.sh, and do the dry run (admin/README.md)."
}

case "${1:-}" in project) project ;; repos) shift; repos "$@" ;; app) shift; app "$@" ;; *) sed -n '2,8p' "$0"; exit 1 ;; esac
