#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# admin/org-setup.sh: one-time GitHub setup of the ai-os-org organisation (design "Bootstrap", steps 2–6).
#
# An org owner runs the subcommands in order (project → repos → app); admin/README.md walks through them.
# Idempotent: each step checks what exists before it creates or changes anything, so re-running is safe.
# Run it with no arguments for usage.
# -----------------------------------------------------------------------------
set -euo pipefail

usage() {
  cat <<'EOF'
usage:
  ./admin/org-setup.sh project                                     # step 2: org Project + Status options; prints project_number
  ./admin/org-setup.sh repos <src-dir>                             # steps 3–6: create + push repos, settings, teams, labels
  ./admin/org-setup.sh app <app-id> <client-id> <private-key.pem>  # after the App exists: environments, secrets, rulesets
env:
  VISIBILITY=public|private  default public: on the Free plan, rulesets and environments need public repos
  BYPASS_ADMINS=1            lets org admins merge PRs without the required approvals (solo setups only; never in a team)
  FACTORY_SPECS_DIR=<dir>    where factory-specs is checked out, for its first push (default: <src-dir>/..)
EOF
}

ORG=ai-os-org
VIS=${VISIBILITY:-public}
ACTIONS_APP=15368   # the app id of GitHub Actions, which reports the `ci` and `validate` checks
REPOS=(specs workspace svc-payments svc-orders web-app e2e-tests .github factory-specs)   # every repo in the org
CODE=(svc-payments svc-orders web-app e2e-tests)                            # repos whose PRs go through QA

# say <text>: a section heading in the output.
say() { printf '\n== %s\n' "$*"; }

# The org's plan decides what private repos can enforce.
plan=$(gh api "orgs/$ORG" -q .plan.name)
if [ "$VIS" = private ] && [ "$plan" = free ]; then
  echo "WARNING: $ORG is on the Free plan: rulesets and environments are not enforced on private repos. Use VISIBILITY=public or upgrade."
fi

# --- project: the org Project and its Status column (step 2) --------------------
project() {
  local number field_id have want
  say "org Project 'ai-os Delivery'"
  number=$(gh project list --owner "$ORG" --format json -q '.projects[] | select(.title == "ai-os Delivery") | .number' | head -1)
  [ -n "$number" ] || number=$(gh project create --owner "$ORG" --title "ai-os Delivery" --format json -q .number)

  # Set the Status options, unless they're already exactly these. The list in `want` must match the mutation below.
  field_id=$(gh project field-list "$number" --owner "$ORG" --format json -q '.fields[] | select(.name == "Status") | .id')
  have=$(gh project field-list "$number" --owner "$ORG" --format json -q '[.fields[] | select(.name == "Status") | .options[].name] | join(",")')
  want="Todo,In Progress,QA,QA Failed,Ready to Merge,Done"
  if [ "$have" != "$want" ]; then
    gh api graphql -f query='mutation($f: ID!) { updateProjectV2Field(input: { fieldId: $f, singleSelectOptions: [
        { name: "Todo", color: GRAY, description: "Created by the factory App" },
        { name: "In Progress", color: BLUE, description: "Assigned; being implemented" },
        { name: "QA", color: PURPLE, description: "A QA run is testing the PR heads" },
        { name: "QA Failed", color: RED, description: "QA, or the run on main, failed" },
        { name: "Ready to Merge", color: GREEN, description: "factory/qa green on every PR head" },
        { name: "Done", color: GREEN, description: "Archived; issue closed" } ] }) { projectV2Field { ... on ProjectV2SingleSelectField { id } } } }' \
      -f f="$field_id" >/dev/null
  fi

  echo "project_number: $number   (Status: $(gh project field-list "$number" --owner "$ORG" --format json -q '[.fields[] | select(.name == "Status") | .options[].name] | join(", ")'))"
  echo "MANUAL: in the Project's Workflows, turn on 'Item added to project → Todo' and 'Item closed → Done'."
}

# --- repos: teams, repos, settings, access and labels (steps 3–6) ----------------
# setup_repos <src-dir>: <src-dir> holds one local git repo per name in REPOS, pushed to GitHub if it isn't there yet.
setup_repos() {
  local src=${1:?dir holding the repo folders} team repo dir auto_merge number
  say "teams"
  for team in architects product-leads platform qa; do
    gh api "orgs/$ORG/teams/$team" >/dev/null 2>&1 || gh api "orgs/$ORG/teams" -f name="$team" -f privacy=closed >/dev/null
    echo "team $team"
  done

  for repo in "${REPOS[@]}"; do
    say "repo $repo"
    if ! gh api "repos/$ORG/$repo" >/dev/null 2>&1; then
      gh repo create "$ORG/$repo" "--$VIS" --disable-wiki >/dev/null
      echo "created ($VIS)"
    fi

    # First push: only when the local repo exists and GitHub doesn't have a main branch yet.
    dir="$src/$repo"
    # factory-specs is checked out above the other clones (they live in its repos/ folder), not beside them.
    if [ "$repo" = factory-specs ]; then dir=${FACTORY_SPECS_DIR:-$src/..}; fi
    if [ -d "$dir/.git" ] && ! git -C "$dir" ls-remote --exit-code origin main >/dev/null 2>&1; then
      git -C "$dir" remote get-url origin >/dev/null 2>&1 || git -C "$dir" remote add origin "git@github.com:$ORG/$repo.git"
      git -C "$dir" push -q -u origin main && echo "pushed main"
    fi

    # Squash merges only, delete branches on merge. Only specs allows auto-merge (closeout's archive PRs).
    auto_merge=false
    if [ "$repo" = specs ]; then auto_merge=true; fi
    gh api -X PATCH "repos/$ORG/$repo" -F allow_squash_merge=true -F allow_merge_commit=false -F allow_rebase_merge=false \
      -F delete_branch_on_merge=true -F allow_auto_merge="$auto_merge" \
      -F squash_merge_commit_title=PR_TITLE -F has_projects=false >/dev/null

    # Secret scanning and push protection (available on public repos, or on a paid plan).
    if [ "$VIS" = public ] || [ "$plan" != free ]; then
      if gh api -X PATCH "repos/$ORG/$repo" --input - >/dev/null \
           <<<'{"security_and_analysis":{"secret_scanning":{"status":"enabled"},"secret_scanning_push_protection":{"status":"enabled"}}}'; then
        echo "secret scanning + push protection on"
      else
        echo "note: couldn't enable push protection (plan?)"
      fi
    fi
  done

  # Who may write where. Code owners need write access for their reviews to count.
  say "team access (code owners need write)"
  for repo in "${REPOS[@]}"; do
    gh api -X PUT "orgs/$ORG/teams/platform/repos/$ORG/$repo" -f permission=maintain >/dev/null
  done
  for team in architects product-leads; do
    gh api -X PUT "orgs/$ORG/teams/$team/repos/$ORG/specs" -f permission=push >/dev/null
  done
  gh api -X PUT "orgs/$ORG/teams/qa/repos/$ORG/e2e-tests" -f permission=push >/dev/null
  for repo in svc-payments svc-orders web-app; do
    gh api -X PUT "orgs/$ORG/teams/architects/repos/$ORG/$repo" -f permission=push >/dev/null
  done

  say "labels on specs"
  gh label create feature -R "$ORG/specs" --color 1D76DB --description "A factory change card" --force >/dev/null
  gh label create verified-on-main -R "$ORG/specs" --color 0E8A16 --description "Set only by the factory App" --force >/dev/null

  # Link the Project (its number is recorded in specs/repos.yaml) to the specs repo.
  number=$(yq '.project_number' "$src/specs/repos.yaml")
  gh project link "$number" --owner "$ORG" --repo "$ORG/specs" >/dev/null 2>&1 || true
  echo "MANUAL next: create the GitHub App (admin/README.md), then: ./admin/org-setup.sh app <app-id> <client-id> <key.pem>"
}

# --- Ruleset helpers (used by app) ----------------------------------------------

# ruleset <repo> <name> <rules-json> [<bypass-json>]: create or update a ruleset on the repo's default branch.
# With BYPASS_ADMINS=1, org admins may also merge PRs without the required approvals.
ruleset() {
  local repo=$1 name=$2 rules=$3 bypass=${4:-[]} id body
  if [ "${BYPASS_ADMINS:-0}" = 1 ]; then
    bypass=$(jq -c '. + [{actor_id: 1, actor_type: "OrganizationAdmin", bypass_mode: "pull_request"}]' <<<"$bypass")
  fi
  body=$(jq -n --arg n "$name" --argjson rules "$rules" --argjson b "$bypass" \
    '{name:$n, target:"branch", enforcement:"active", bypass_actors:$b, conditions:{ref_name:{include:["~DEFAULT_BRANCH"], exclude:[]}}, rules:$rules}')
  id=$(gh api "repos/$ORG/$repo/rulesets" -q ".[] | select(.name == \"$name\") | .id" | head -1)
  if [ -n "$id" ]; then
    gh api -X PUT "repos/$ORG/$repo/rulesets/$id" --input - <<<"$body" >/dev/null
    echo "ruleset $repo: updated"
  else
    gh api -X POST "repos/$ORG/$repo/rulesets" --input - <<<"$body" >/dev/null
    echo "ruleset $repo: created"
  fi
}

# pr_rule <approvals> <code-owner-review true|false>: changes only via a squash-merged PR, with that many approvals.
pr_rule() {
  jq -nc --argjson n "$1" --argjson co "$2" '{type:"pull_request", parameters:{required_approving_review_count:$n,
    require_code_owner_review:$co, dismiss_stale_reviews_on_push:false, require_last_push_approval:false,
    required_review_thread_resolution:false, allowed_merge_methods:["squash"]}}'
}

# checks_rule <checks-json>: these status checks must pass before merging. Each check is {context, integration_id},
# so only that app can satisfy it.
checks_rule() {
  jq -nc --argjson c "$1" '{type:"required_status_checks", parameters:{strict_required_status_checks_policy:false,
    do_not_enforce_on_create:true, required_status_checks:$c}}'
}

# --- app: environments, secrets and rulesets, once the GitHub App exists -----------
app() {
  local app_id=${1:?app id} client_id=${2:?client id} key=${3:?private key .pem} repo base qa approvals code_owners
  [ -f "$key" ] || { echo "no key file $key"; exit 1; }
  gh api "orgs/$ORG/installations" -q ".installations[] | select(.app_id == $app_id) | .repository_selection" | grep -q all \
    || { echo "STOP: the App ($app_id) is not installed on all repositories of $ORG"; exit 1; }

  # The workflows that act as the App run in the `factory` environment, and only from main. They get its
  # credentials from there.
  for repo in specs workspace .github; do
    say "environment factory on $repo (deployment branches: main only)"
    gh api -X PUT "repos/$ORG/$repo/environments/factory" --input - >/dev/null \
      <<<'{"deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}}'
    gh api "repos/$ORG/$repo/environments/factory/deployment-branch-policies" -q '.branch_policies[].name' | grep -qx main \
      || gh api -X POST "repos/$ORG/$repo/environments/factory/deployment-branch-policies" -f name=main -f type=branch >/dev/null
    gh variable set FACTORY_APP_CLIENT_ID --env factory -R "$ORG/$repo" --body "$client_id"
    gh secret set FACTORY_APP_KEY --env factory -R "$ORG/$repo" < "$key"
  done

  say "rulesets"
  # Every default branch: no deletion, no force-push.
  base='[{"type":"deletion"},{"type":"non_fast_forward"}]'
  # The factory's own repos also need `merge-order` from Actions: a PR can't merge before the PRs its body
  # declares with "Merge after: ai-os-org/<repo>#<n>" (.github/workflows/merge-order.yml in each of them).
  order="{\"context\":\"merge-order\",\"integration_id\":$ACTIONS_APP}"
  validated="[{\"context\":\"validate\",\"integration_id\":$ACTIONS_APP},$order]"
  # specs: 1 code-owner approval, plus `validate` and `merge-order`.
  ruleset specs main "$(jq -c --argjson p "$(pr_rule 1 true)" --argjson c "$(checks_rule "$validated")" '. + [$p, $c]' <<<"$base")"
  # factory-specs (specs for developing the factory itself): the same as specs.
  ruleset factory-specs main "$(jq -c --argjson p "$(pr_rule 1 true)" --argjson c "$(checks_rule "$validated")" '. + [$p, $c]' <<<"$base")"
  # workspace: 1 code-owner approval, plus `merge-order`.
  ruleset workspace main "$(jq -c --argjson p "$(pr_rule 1 true)" --argjson c "$(checks_rule "[$order]")" '. + [$p, $c]' <<<"$base")"
  # Code repos: `ci` from Actions plus `factory/qa` from the App. No approvals needed, because QA is the gate,
  # except e2e-tests: the tests decide what QA passes, so the qa team reviews them (1 code-owner approval).
  qa="[{\"context\":\"ci\",\"integration_id\":$ACTIONS_APP},{\"context\":\"factory/qa\",\"integration_id\":$app_id}]"
  for repo in "${CODE[@]}"; do
    approvals=0
    code_owners=false
    if [ "$repo" = e2e-tests ]; then
      approvals=1
      code_owners=true
    fi
    ruleset "$repo" main "$(jq -c --argjson p "$(pr_rule $approvals $code_owners)" --argjson c "$(checks_rule "$qa")" '. + [$p, $c]' <<<"$base")"
  done
  # .github: PRs without approvals, plus `merge-order`; the App may always bypass (it commits the nightly REPOSITORY.md).
  ruleset .github main "$(jq -c --argjson p "$(pr_rule 0 false)" --argjson c "$(checks_rule "[$order]")" '. + [$p, $c]' <<<"$base")" \
    "[{\"actor_id\":$app_id,\"actor_type\":\"Integration\",\"bypass_mode\":\"always\"}]"

  say "first runs"
  gh workflow run repo-index.yml -R "$ORG/.github" && echo "repo-index started (check it: gh run list -R $ORG/.github)"
  echo "Then: clone workspace as ~/ai-os, ./bootstrap.sh, and do the dry run (admin/README.md)."
}

case "${1:-}" in
  project) project ;;
  repos)   shift; setup_repos "$@" ;;
  app)     shift; app "$@" ;;
  *)       usage; exit 1 ;;
esac
