#!/usr/bin/env bash
# Exit 2 + stderr = "keep working" in both Claude Code and Codex. Advisory only.
in=$(cat); [ "$(jq -r '.stop_hook_active // false' <<<"$in")" = true ] && exit 0
ROOT=${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel)}
id=$(cat "$ROOT/.factory/active-feature" 2>/dev/null) || exit 0; rep="$ROOT/.factory/verify/$id.json"
if [ -f "$rep" ] && [ "$(jq -r .status "$rep")" = failed ]; then
  echo "Local verify for $id failed. Read $rep, fix, and re-run ./scripts/verify.sh $id — or tell the human why you stopped." >&2; exit 2
fi
exit 0
