# workspace — the ai-os software factory

This repo is the folder you work from (`~/ai-os`). It holds the factory scripts, the agent skills, the Compose stack and
the QA workflow. Every other repo is cloned into `repos/` by `./bootstrap.sh`:

```
~/ai-os/                 ← this repo (workspace)
├── repos/
│   ├── specs/           ← OpenSpec store: briefs, PRDs, changes, repos.yaml
│   ├── svc-payments/
│   ├── svc-orders/
│   ├── web-app/
│   └── e2e-tests/
├── scripts/  .claude/  .codex/  compose.yaml  env/  seed/ …
└── REPOS.md             ← the org index (generated, not committed)
```

**Setting up the factory in a new GitHub org?** An org owner does that once, before anyone else can start: the Project,
the repos and teams, the `ai-os-factory` GitHub App, the rulesets and the dry run. Follow
[admin/README.md](admin/README.md), then come back here for step 1 below. Everyone else starts at
[Before you start](#before-you-start).

## Before you start

**Access:** you need to be a member of the `ai-os-org` GitHub org and in a team with write access to the repos you'll
change:
- `architects`: specs and the code repos
- `product-leads`: specs
- `qa`: e2e-tests
- `platform`: every repo

**Install these tools.** You don't need service toolchains: all code builds and runs in containers.

| Tool | Version | Why | Install |
| --- | --- | --- | --- |
| git | any recent | the repos | your OS package manager |
| GitHub CLI `gh` | ≥ 2.60 | clones, PRs, issues, QA runs | <https://cli.github.com> · `brew install gh` |
| Docker with Compose v2 | Engine ≥ 24 | unit tests, the stack, e2e | Docker Desktop, or Docker Engine + `docker-compose-plugin` |
| Node.js + npm | ≥ 22 | runs the OpenSpec CLI only | <https://nodejs.org>, `nvm install 22` or `brew install node@22` |
| jq | ≥ 1.6 | script plumbing | `brew install jq` · `sudo apt install jq` |
| yq (**mikefarah**) | v4 | reads YAML in scripts | `brew install yq` · `sudo snap install yq` · [release binary](https://github.com/mikefarah/yq/releases) |
| gitleaks | ≥ 8.18 | blocks secrets before every push | `brew install gitleaks` · [release binary](https://github.com/gitleaks/gitleaks/releases) |
| Claude Code and/or Codex | latest | the agent | `npm i -g @anthropic-ai/claude-code` · `npm i -g @openai/codex` |

Notes:
- Install yq from **mikefarah**. The Python `yq` from pip or apt is a different tool with the same name, and
  `bootstrap.sh` refuses it.
- `npm i -g` must work without `sudo`. Bootstrap installs `@fission-ai/openspec` globally. With nvm or Homebrew Node
  this works out of the box. With a system Node, run `npm config set prefix ~/.local` and put `~/.local/bin` on your PATH.
- On Linux, add yourself to the `docker` group so `docker` works without `sudo`: `sudo usermod -aG docker $USER`, then
  log out and back in.

Check your setup:

```sh
git --version; gh --version; docker compose version; node --version; jq --version; yq --version; gitleaks version
```

## Getting started

1. **Sign in to GitHub** (once per machine):
   ```sh
   gh auth login                 # GitHub.com, HTTPS or SSH, log in with a browser
   gh auth setup-git             # lets git use the gh login
   ```
2. **Clone this repo as `~/ai-os` and bootstrap it:**
   ```sh
   gh repo clone ai-os-org/workspace ~/ai-os
   cd ~/ai-os && ./bootstrap.sh
   ```
   Bootstrap is safe to re-run; run it again whenever `repos/specs/repos.yaml` gains a repo. It does six things:
   - clones every repo into `repos/`, or fetches the ones already there
   - moves clones left at the top level by older versions into `repos/`
   - installs OpenSpec 2.2.0
   - registers `repos/specs` as the `ai-os` store
   - adds the `openspec-*` skills for both agents
   - writes the org index to `REPOS.md`
3. **Smoke-test the stack** (the first run builds every image and takes a few minutes):
   ```sh
   make smoke
   ```
   It starts every service, runs the e2e suite once and tears everything down. Two passing tests means you're ready.
4. **Start your agent in `~/ai-os`:**
   - **Claude Code:** run `claude`, then type `/factory:`. All 14 factory skills should be listed.
   - **Codex:** run `codex` and trust the project, so `.codex/config.toml`, the rules and the Stop hook load. Then open
     `/plugins` and install `factory` from the `ai-os` marketplace. The skills are `$factory:<name>`.
5. **Start and end every session with `/factory:update`.** After PRs merge on GitHub, your local clones are behind until
   you update. It pulls workspace, specs and every repo, fast-forwarding each default branch. It also leaves and deletes
   local feature branches whose PRs merged, and clones repos the catalog gained. It never touches uncommitted or unpushed
   work: it reports it as `keep`. Behind the skill is `./scripts/update.sh`, which you can also run yourself.
6. **Pick up where you or a teammate left off:** `/factory:resume`. It lists the cards assigned to you and the open spec
   branches. Or start new work:
   - a new PRD: `/factory:spec-prd <prd-id>`
   - a Todo card: `/factory:feature-start <issue>`

Moving to another machine? Run `/factory:checkpoint` before you leave. Then do steps 1–2 on the new machine and run
`/factory:resume <prd>`.

## How it works

- **Flow:** `/factory:spec-prd` → `/factory:spec-plan` → `/factory:spec-pr` → code owners merge, and the App makes
  Todo cards → `/factory:feature-start <issue>` → `/factory:feature-verify` → `/factory:feature-pr` →
  `/factory:feature-qa` → `/factory:feature-merge` → `/factory:feature-closeout`.
  Start and end of a session: `/factory:update`. Any time: `/factory:checkpoint`, `/factory:resume`.
- **Gates live on GitHub:**
  - rulesets
  - the `factory/qa` status, which only the App sets
  - the `verified-on-main` label, which only the App adds

  Everything in `scripts/` and the agent adapters only catches mistakes.
- **Layout:**
  - `scripts/`: the local factory scripts
  - `.claude/skills/factory/`: the plugin, shared by both agents
  - `.claude/settings.json` and `.codex/`: the agent adapters
  - `compose.yaml`, `env/` and `seed/`: the stack QA runs
  - `.github/workflows/qa-e2e.yml`: QA
  - `admin/`: one-time org setup
- **Changing the factory:** open a reviewed PR to this repo. `main` can't be pushed to directly. A feature may change
  only `env/` and `seed/`.

## Changing the factory

You need two more tools only if you change the factory itself: `scripts/`, `bootstrap.sh`, `admin/` or the workflows.

| Tool | Version | Why | Install |
| --- | --- | --- | --- |
| ShellCheck | ≥ 0.10 | lints every shell script | `brew install shellcheck` · `sudo apt install shellcheck` · [release binary](https://github.com/koalaman/shellcheck/releases) |
| actionlint | ≥ 1.7 | lints the workflows, and their `run:` scripts through ShellCheck | `brew install actionlint` · [release binary](https://github.com/rhysd/actionlint/releases) |

Run both from the repo root before you open the PR. Both must come back clean:

```sh
shellcheck $(git ls-files '*.sh')
actionlint
```

Settings live in two files:
- `.shellcheckrc`: follows `lib.sh` and allows Markdown backticks in single quotes.
- `.github/actionlint.yaml`: ignores actionlint's outdated metadata for `create-github-app-token@v3`.

If you change `.codex/rules/factory.rules`, check a command against it with
`codex execpolicy check --rules .codex/rules/factory.rules -- <command>`. Make the same change in `.claude/settings.json` in
the same PR.

## Troubleshooting

- **`Install <tool> first`:** that tool isn't on your PATH. See the table above.
- **`Install mikefarah/yq v4`:** you have the Python yq. Install mikefarah/yq v4 and make sure it comes first on your PATH.
- **`permission denied … docker.sock`:** you're not in the `docker` group yet (see the notes above).
- **`make smoke` times out waiting for a service:** look at `docker compose logs <service>`, then clean up with
  `docker compose --profile e2e down -v`.
- **`STOP: factory files differ from origin/main`:** you edited a file under `scripts/`, `.claude/`, `.codex/` or a
  similar factory path. Move that edit to a PR, then `git restore` the files.
