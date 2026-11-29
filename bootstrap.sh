#!/usr/bin/env bash
# bootstrap.sh — run from ~/ai-os (clone of ai-os-org/workspace). Needs git, gh, yq, jq, node>=22, docker, gitleaks. Safe to re-run.
set -euo pipefail; cd "$(dirname "$0")"
for t in git gh yq jq node docker gitleaks; do command -v "$t" >/dev/null || { echo "Install $t first"; exit 1; }; done
yq --version | grep -q mikefarah || { echo "Install mikefarah/yq v4 (the Python yq is a different tool)"; exit 1; }
ORG=ai-os-org; REPOS=specs/repos.yaml; OPENSPEC=2.2.0
[ -d specs/.git ] || gh repo clone "$ORG/specs" specs -- --quiet
git -C specs pull --quiet --ff-only || true
for r in $(yq '.repos[] | select(.kind != "workspace" and .kind != "specs") | .name' "$REPOS"); do
  if [ -d "$r/.git" ]; then git -C "$r" fetch --prune --quiet && echo "ok   $r"
  else gh repo clone "$ORG/$r" "$r" -- --quiet && echo "new  $r"; fi
done
[ "$(openspec --version 2>/dev/null)" = "$OPENSPEC" ] || npm i -g "@fission-ai/openspec@$OPENSPEC"   # pin; stores are beta
openspec store register "$PWD/specs" --yes >/dev/null 2>&1 || true
openspec config set defaultStore "$(yq '.default_store' "$REPOS")"
openspec init --scope project --tools claude,codex --no-animation >/dev/null   # openspec-* skills for both agents
mkdir -p .claude/skills
for s in .agents/skills/openspec*; do                 # Claude Code reads .claude/skills
  [ -e ".claude/skills/$(basename "$s")" ] || ln -s "../../$s" ".claude/skills/$(basename "$s")"
done
git checkout -- openspec/config.yaml 2>/dev/null || true   # keep the store pointer if init touched it
command -v codex >/dev/null && echo "Codex: open /plugins and install 'factory' from the 'ai-os' marketplace"
make index                                           # required: agents find repos through REPOS.md
openspec doctor
