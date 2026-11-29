#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# scripts/hooks/require-verify.sh: the Stop hook for Claude Code (.claude/settings.json) and Codex (.codex/hooks.json).
#
# When the agent is about to stop and the active feature's last local verify failed, send it back to work.
# In both agents, exit 2 with a message on stderr means "keep working"; exit 0 lets the agent stop.
#
# Input (stdin): the hook event as JSON. stop_hook_active=true means the agent was already sent back once, so let it
# stop this time instead of looping.
# Advisory only. No `set -e` on purpose: a hook error must never trap the agent, so errors fall through to exit 0.
# -----------------------------------------------------------------------------
input=$(cat)
[ "$(jq -r '.stop_hook_active // false' <<<"$input")" = true ] && exit 0

# Claude Code sets CLAUDE_PROJECT_DIR; elsewhere (Codex), use the repo's top level.
ROOT=${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel)}
id=$(cat "$ROOT/.factory/active-feature" 2>/dev/null) || exit 0   # no active feature, so nothing to check
report="$ROOT/.factory/verify/$id.json"                           # written by verify.sh

if [ -f "$report" ] && [ "$(jq -r .status "$report")" = failed ]; then
  echo "Local verify for $id failed. Read $report, fix, and re-run ./scripts/verify.sh $id — or tell the human why you stopped." >&2
  exit 2
fi
exit 0
