#!/usr/bin/env bash
# usage: ./scripts/git.sh <repo> <subcommand> [args] — a repo from the catalog, an allowed subcommand, allowed options only
set -euo pipefail; . "$(dirname "$0")/lib.sh"
r=${1:?repo}; sub=${2:?subcommand}; shift 2
yq '.repos[].name' "$REPOS" | grep -qx "$r" || { echo "unknown repo '$r'"; exit 1; }
case "$sub" in
  status) ok="-s --short -b --branch --porcelain" ;;        diff) ok="--stat --name-only --name-status --cached --staged" ;;
  log)    ok="--oneline -n -1 -5 -10 -20 --stat --graph" ;;  show) ok="--stat --name-only" ;;
  add)    ok="-A --all -u" ;;                                commit) ok="-m --no-edit" ;;
  switch) ok="-c --track" ;;                                 fetch) ok="--prune -q --quiet" ;;
  branch) ok="--show-current -a -vv" ;;                      restore) ok="--staged --source" ;;
  *) echo "git $sub isn't available to the agent; push, merge and rebase go through the factory skills"; exit 1 ;;
esac
prev=""
for a in "$@"; do
  if [[ "$a" == -* && "$a" != "--" && "$prev" != "-m" ]] && [[ " $ok " != *" ${a%%=*} "* ]]; then
    echo "option $a is not allowed for git $sub"; exit 1; fi
  prev=$a
done
exec git -C "$(dir_of "$r")" "$sub" "$@"
