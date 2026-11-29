#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# bootstrap.sh: set up (or repair) a developer machine for the factory. Safe to re-run.
#
# usage: ./bootstrap.sh        (from ~/ai-os, your clone of ai-os-org/workspace)
# needs: git, gh (logged in), mikefarah yq v4, jq, node >= 22, docker, gitleaks >= 8.19 (with `gitleaks git`)
#
#   1. checks the tools
#   2. clones specs and every repo in the catalog into repos/ (or fetches the ones already there)
#   3. installs the pinned OpenSpec CLI
#   4. registers repos/specs as the OpenSpec store (no global default: each repo's openspec/config.yaml points at it)
#   5. installs the openspec-* skills for Claude Code and Codex
#   6. refreshes REPOS.md and runs `openspec doctor`
# -----------------------------------------------------------------------------
set -euo pipefail
cd "$(dirname "$0")"

# The pinned OpenSpec CLI version (its stores are beta). update.sh reads this line to warn when a machine has
# drifted, so keep it a plain assignment at the very start of a line.
OPENSPEC=2.2.0
ORG=ai-os-org
REPOS=repos/specs/repos.yaml   # the repo catalog

# --- 1. Tools -----------------------------------------------------------------
for tool in git gh yq jq node docker gitleaks; do
  command -v "$tool" >/dev/null || { echo "Install $tool first"; exit 1; }
done
yq --version | grep -q mikefarah || { echo "Install mikefarah/yq v4 (the Python yq is a different tool)"; exit 1; }
# checkpoint.sh scans with `gitleaks git` (gitleaks 8.19+). Test the command itself: distro builds report their
# version as "version is set by build process", so the version string can't be compared.
gitleaks git --help >/dev/null 2>&1 \
  || { echo "Install gitleaks 8.19 or later (release binary or brew; Ubuntu's apt package is too old)"; exit 1; }

# --- 2. Clones: every repo except workspace lives in repos/ -------------------
mkdir -p repos
# specs first: it holds the catalog that lists the rest.
[ -d repos/specs/.git ] || gh repo clone "$ORG/specs" repos/specs -- --quiet
git -C repos/specs pull --quiet --ff-only || true   # best effort: specs may be on a feature branch
for repo in $(yq '.repos[] | select(.kind != "workspace" and .kind != "specs") | .name' "$REPOS"); do
  if [ -d "repos/$repo/.git" ]; then
    git -C "repos/$repo" fetch --prune --quiet && echo "ok   $repo"
  else
    gh repo clone "$ORG/$repo" "repos/$repo" -- --quiet && echo "new  $repo"
  fi
done

# --- 3. The OpenSpec CLI, at the pinned version -------------------------------
[ "$(openspec --version 2>/dev/null)" = "$OPENSPEC" ] || npm i -g "@fission-ai/openspec@$OPENSPEC"

# --- 4. The OpenSpec store ----------------------------------------------------
# The store id comes from the store's own metadata. If it is registered at another path (an older clone),
# move the registration here; `store register` alone would fail and keep the stale path.
store=$(yq '.id' repos/specs/.openspec-store/store.yaml)
want=$(realpath repos/specs)
have=$(openspec store list --json | jq -r --arg id "$store" '.stores[] | select(.id == $id) | .root')
if [ -n "$have" ] && [ "$(realpath -m "$have")" != "$want" ]; then
  openspec store unregister "$store" >/dev/null
  have=
fi
[ -n "$have" ] || openspec store register "$want" --id "$store" --yes >/dev/null
# No global defaultStore: with one set, OpenSpec run in any directory on the machine writes into this store.
# Older bootstraps set it, so remove it if it still names this store.
if [ "$(openspec config get defaultStore 2>/dev/null || true)" = "$store" ]; then
  openspec config unset defaultStore >/dev/null
fi

# --- 5. The openspec-* skills, for both agents --------------------------------
# init writes them to .agents/skills; Claude Code reads .claude/skills, so link each one there too.
openspec init --scope project --tools claude,codex --no-animation >/dev/null
mkdir -p .claude/skills
for skill in .agents/skills/openspec*; do
  name=$(basename "$skill")
  [ -e ".claude/skills/$name" ] || ln -s "../../$skill" ".claude/skills/$name"
done
git checkout -- openspec/config.yaml 2>/dev/null || true   # init may rewrite it; keep the committed store pointer
command -v codex >/dev/null && echo "Codex: open /plugins and install 'factory' from the 'ai-os' marketplace"

# --- 6. The repo index, then OpenSpec's own health check ----------------------
make index   # required: agents find repos through REPOS.md
openspec doctor
