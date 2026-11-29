# shellcheck shell=bash
# -----------------------------------------------------------------------------
# scripts/lib.sh: shared settings and helpers for the factory scripts.
#
# Sourced (not run) by every script in scripts/, and by .github/workflows/qa-e2e.yml (for compose_ok).
# Side effect: sourcing it makes the workspace root the current directory, so every path the scripts use
# (repos/…, .factory/…, scripts/…) is relative to the workspace clone (~/ai-os).
#
# The checks here catch mistakes by people and agents. They are not a security boundary: the real gate is
# GitHub (rulesets, plus the factory App's factory/qa check on every PR).
# -----------------------------------------------------------------------------

# --- Configuration ------------------------------------------------------------

ORG=ai-os-org
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)   # the workspace clone
cd "$ROOT" || exit 1
REPOS=repos/specs/repos.yaml                             # the repo catalog (it lives in the specs repo)

# The factory GitHub App: its bot login (e.g. "ai-os-factory[bot]") and its app slug ("ai-os-factory").
# Falls back to the default when specs isn't cloned yet (first run of bootstrap/resume).
BOT=$(yq '.app_bot' "$REPOS" 2>/dev/null || echo 'ai-os-factory[bot]')
APP=${BOT%\[bot\]}

# --- Output -------------------------------------------------------------------

# die <message> [exit-code]: print the message and end the script (exit 1 unless a code is given).
# Like every other line the scripts print, it goes to stdout, so skills read messages in order.
# Called inside $(…) it only ends that subshell, the same as a plain `exit` would.
die() { echo "$1"; exit "${2:-1}"; }

# --- The repo catalog and local checkouts -------------------------------------

# repos: every repo except specs, in merge order (the order they appear in repos.yaml). Includes workspace.
repos() { yq '.repos[] | select(.kind != "specs") | .name' "$REPOS"; }

# dir_of <repo>: where a repo is checked out. workspace is the root itself; every other repo lives in repos/.
dir_of() { if [ "$1" = workspace ]; then echo .; else echo "repos/$1"; fi; }

# change_repos <change-id>: the repos a change touches (x-repos in its .openspec.yaml, in the local specs checkout).
change_repos() { yq '.["x-repos"][]' "repos/specs/openspec/changes/$1/.openspec.yaml"; }

# default_ref <dir>: the remote's default branch as a ref, e.g. "origin/main".
default_ref() { git -C "$1" symbolic-ref --short refs/remotes/origin/HEAD; }

# is_clean <dir>: true when the checkout has no uncommitted or untracked changes.
is_clean() { [ -z "$(git -C "$1" status --porcelain)" ]; }

# reverse: print stdin's lines in reverse order (a portable `tac`).
reverse() { sed '1!G;h;$!d'; }

# --- GitHub lookups -----------------------------------------------------------

# me: your GitHub login.
me() { gh api user -q .login; }

# issue_of <change-id>: the number of the change's card (a specs issue labelled change:<id>, created by the App).
# Empty if there is none. Cards from anyone else are ignored, so a hand-made issue can't pose as a card.
issue_of() {
  gh issue list -R "$ORG/specs" --state all --label "change:$1" --author "app/$APP" \
    --json number -q '.[0].number // empty'
}

# change_of <issue>: the reverse of issue_of. It prints the change id from the issue's change:<id> label, but only if the App
# created the issue; otherwise it prints nothing.
change_of() {
  gh issue view "$1" -R "$ORG/specs" --json labels,author \
    -q "select(.author.login | test(\"^(app/)?$APP(\\\\[bot\\\\])?\$\")) | .labels[].name | select(startswith(\"change:\")) | ltrimstr(\"change:\")" \
    | head -1
}

# verified <issue>: true when the App added the verified-on-main label and nobody has removed it since.
# Reads the label history rather than the current labels, so a label a person added by hand doesn't count.
verified() {
  [ "$(gh api "repos/$ORG/specs/issues/$1/events" --paginate | jq -rs --arg bot "$BOT" '
       [add[] | select((.event == "labeled" or .event == "unlabeled") and .label.name == "verified-on-main")] | last
       | if . != null and .event == "labeled" and .actor.login == $bot then "yes" else "no" end')" = yes ]
}

# open_pr <repo> <head-branch>: the number of the open PR from that branch. Only branches in the org's own repo count
# (a fork could use the same branch name). Empty if there is none.
open_pr() {
  gh pr list -R "$ORG/$1" --head "$2" --state open --json number,headRepositoryOwner \
    -q ".[] | select(.headRepositoryOwner.login == \"$ORG\") | .number" | head -1
}

# merged_head <repo> <branch>: the head commit of the latest merged PR from that branch. Empty if there is none.
# The local branch merged as-is if it still points at this commit, so it's safe to delete.
merged_head() {
  gh pr list -R "$ORG/$1" --head "$2" --state merged --json headRefOid -q '.[0].headRefOid // empty' 2>/dev/null
}

# --- QA runs (request-qa.sh and qa-result.sh) ----------------------------------

# parse_qa_flags [--main] [--revert]: sets mode (pr|main) and revert (true|false). Ignores other arguments.
#   pr:   test the open PR heads before merging.  main: test main after merging.  revert: the revert/<id> PRs.
# shellcheck disable=SC2034  # mode and revert are read by the calling script
parse_qa_flags() {
  local arg
  mode="pr"
  revert=false
  for arg in "$@"; do
    case "$arg" in
      --main)   mode=main ;;
      --revert) revert=true ;;
    esac
  done
}

# qa_title <mode> <revert> <issue>: the display title of a qa-e2e run, e.g. "QA specs#12" or "Main e2e revert specs#12".
# The workflow sets the same title. The scripts find their run by its title.
qa_title() {
  local kind=QA suffix=""
  if [ "$1" = main ]; then kind="Main e2e"; fi
  if [ "$2" = true ]; then suffix=" revert"; fi
  echo "$kind$suffix specs#$3"
}

# qa_stage <mode>: the factory stage a QA event belongs to, for history.sh (9 = PR QA, 10 = merge and main e2e).
qa_stage() { if [ "$1" = pr ]; then echo 9; else echo 10; fi; }

# --- Guards -------------------------------------------------------------------

# guard_factory: a tripwire. Refuse to run when factory files (scripts, agent settings, workflows…) differ from
# origin/main. Factory changes must go through a reviewed PR to workspace. When offline, it warns and carries on.
guard_factory() {
  git fetch -q origin main 2>/dev/null || { echo "note: offline — can't compare factory files with origin/main"; return 0; }
  git diff --quiet origin/main -- scripts .claude .codex .agents .github admin bootstrap.sh Makefile compose.yaml \
    || die "STOP: factory files differ from origin/main. Change them through a reviewed PR to workspace."
}

# compose_ok: true when compose.yaml uses only allow-listed settings. A feature may edit the stack (env/, seed/),
# but it must not reach the host. That means:
#   - services use only the keys listed below (no ports, privileged, cap_add, network_mode, host mounts…)
#   - volumes are named volumes only (no bind mounts), with no driver options and nothing external
#   - build uses only context/dockerfile/target/args
#   - no top-level secrets or configs
compose_ok() {
  docker compose config --format json | jq -e '
    ([.services[] | keys[]] - ["image","build","environment","env_file","depends_on","healthcheck","deploy","expose",
       "command","entrypoint","profiles","volumes","networks","restart","working_dir","user","labels"] | length == 0)
    and ([.services[].volumes[]? | select(.type != "volume")] | length == 0)
    and ([(.volumes // {})[] | select(.driver != null or .driver_opts != null or .external == true)] | length == 0)
    and ([.services[].build? | objects | keys[]] - ["context","dockerfile","target","args"] | length == 0)
    and (has("secrets") | not) and (has("configs") | not)' >/dev/null
}
