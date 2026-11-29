# workspace — the ai-os software factory

Clone this repo **as** `~/ai-os` and run `./bootstrap.sh`. It clones `specs` first (the catalog lives in
`repos/specs/repos.yaml`), then every other repo into `repos/`, installs OpenSpec and its skills, and fetches the org index
into `REPOS.md`. Then start `claude` or `codex` here.

- **Flow:** `/factory:spec-prd` → `/factory:spec-plan` → `/factory:spec-pr` → (code owners merge; the App makes Todo cards)
  → `/factory:feature-start <issue>` → `/factory:feature-verify` → `/factory:feature-pr` → `/factory:feature-qa`
  → `/factory:feature-merge` → `/factory:feature-closeout`. Any time: `/factory:checkpoint`, `/factory:resume`.
- **Gates live on GitHub:** rulesets, the App-only `factory/qa` status and the App-only `verified-on-main` label.
  Everything in `scripts/` and the agent adapters only catches mistakes.
- **Layout:** `scripts/` (local factory scripts), `.claude/skills/factory/` (the plugin, shared by both agents),
  `.claude/settings.json` and `.codex/` (adapters), `compose.yaml` + `env/` + `seed/` (the stack QA runs),
  `.github/workflows/qa-e2e.yml` (QA), `admin/` (one-time org setup).
- **Changing the factory:** a reviewed PR to this repo. A feature may change only `env/` and `seed/`.
- `make smoke` brings the stack up and runs the e2e suite once, for humans.

Needs git, gh, mikefarah/yq v4, jq, Node ≥ 22, Docker and gitleaks. No service toolchains: all code runs in containers.
