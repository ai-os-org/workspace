#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# scripts/git.sh: the only way agents run git in the factory repos.
#
# usage: ./scripts/git.sh <repo> <subcommand> [args...]
#   <repo>        a repo name from repos/specs/repos.yaml (specs, workspace, svc-orders, …)
#   <subcommand>  one of the subcommands allowed below, each with a short list of allowed options
#
# Agents get read and commit access only: push, merge and rebase go through the factory scripts, which check
# what they do. Agents may run this script in .claude/settings.json and .codex/rules/factory.rules.
#
# exit: git's own exit code, or 1 when the repo, the subcommand or an option is refused.
# -----------------------------------------------------------------------------
set -euo pipefail
. "$(dirname "$0")/lib.sh"

repo=${1:?repo}
sub=${2:?subcommand}
shift 2

yq '.repos[].name' "$REPOS" | grep -qx "$repo" || die "unknown repo '$repo'"

# The options each subcommand accepts. An option is matched on its name, before any '=' (so --source=x matches --source).
case "$sub" in
  status)  allowed="-s --short -b --branch --porcelain" ;;
  diff)    allowed="--stat --name-only --name-status --cached --staged" ;;
  log)     allowed="--oneline -n -1 -5 -10 -20 --stat --graph" ;;
  show)    allowed="--stat --name-only" ;;
  add)     allowed="-A --all -u" ;;
  commit)  allowed="-m --no-edit" ;;
  switch)  allowed="-c --track" ;;
  fetch)   allowed="--prune -q --quiet" ;;
  branch)  allowed="--show-current -a -vv" ;;
  restore) allowed="--staged --source" ;;
  *) die "git $sub isn't available to the agent; push, merge and rebase go through the factory skills" ;;
esac

# Check every argument that looks like an option. Other arguments (paths, refs, branch names) pass through.
# The argument right after -m is the commit message, so it isn't checked even if it starts with '-'.
prev=""
for arg in "$@"; do
  if [[ "$arg" == -* && "$arg" != "--" && "$prev" != "-m" ]] && [[ " $allowed " != *" ${arg%%=*} "* ]]; then
    die "option $arg is not allowed for git $sub"
  fi
  prev=$arg
done

exec git -C "$(dir_of "$repo")" "$sub" "$@"
