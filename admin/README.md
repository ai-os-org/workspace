# Setting up ai-os-org (once, by an org owner)

Follow these steps in order the first time the factory goes into a GitHub org. Developers joining later skip all of this
and follow [Getting started](../README.md#getting-started).

`./admin/org-setup.sh` does everything the GitHub API allows and is safe to re-run. Four things work only in the GitHub
UI: creating the App, installing it, the Project workflows, and merging your own PRs while you're alone.

> **ai-os-org today:** steps 1–7 are done. The repos are public, Project #2 exists and the App is installed.
> Re-run a step only to repair it.

## 1. Before you start

- You're an **owner** of the org.
- You've installed the tools from [Before you start](../README.md#before-you-start). `org-setup.sh` needs `gh`, `jq`, `git`
  and **mikefarah/yq v4** on your PATH.
- Your `gh` login has the scopes for teams, projects, rulesets and pushing workflow files:
  ```sh
  gh auth login                                        # if you aren't logged in yet
  gh auth refresh -h github.com -s admin:org,project,workflow
  gh auth status                                       # Token scopes should list admin:org, project, repo, workflow
  ```
- Pick the repo visibility. On the **Free** plan, GitHub enforces rulesets and deployment environments only on
  **public** repos. Keep them public (the default), or move the org to Team before you use `VISIBILITY=private`. Without
  those two features, nothing enforces the `factory/qa` gate or keeps the App key on `main`.

Run every command below from a clone of `workspace`.

## 2. Create the org Project

```sh
./admin/org-setup.sh project
```

This creates the Project **ai-os Delivery** with Status options Todo, In Progress, QA, QA Failed, Ready to Merge and
Done, then prints `project_number: N`. Put that number in `specs/repos.yaml` as `project_number` (ai-os-org uses `2`).

## 3. Turn on two Project workflows (UI only)

<<<<<<< Updated upstream
- `/factory:` lists 14 skills in Claude Code; `$factory:` does in Codex (else rename skills `factory-<name>`).
- `.codex/hooks.json` loads (trust it in `/hooks`) and the Stop hook fires after a failed verify.
- The QA run sets `factory/qa` on each PR head as `ai-os-factory`, and a hand-merge without it is refused.
- `verified-on-main` appears as `ai-os-factory[bot]`; remove and re-add it by hand, and close-out refuses until a
  fresh `request-qa.sh <id> --main` run relabels it.
=======
Open `https://github.com/orgs/ai-os-org/projects/<N>`, then **⋯ → Workflows**, and turn on:

- **Item added to project** → set Status to **Todo**
- **Item closed** → set Status to **Done**

Give developers **read** access to the Project. The App moves the cards; people don't.

## 4. Create and push the repos, teams and labels

```sh
VISIBILITY=public ./admin/org-setup.sh repos <src>
```

`<src>` is a folder holding the seven repo folders: `specs`, `workspace`, `svc-payments`, `svc-orders`, `web-app`,
`e2e-tests` and `.github`. The step:

- creates each repo and pushes `main`
- sets squash-only merges and branch auto-delete, and turns on secret scanning and push protection
- creates the teams `architects`, `product-leads`, `platform` and `qa`, and gives each its repos (code owners need
  write access)
- creates the `feature` and `verified-on-main` labels on `specs`
- links the Project to `specs`

## 5. Create the GitHub App (UI only)

Open <https://github.com/organizations/ai-os-org/settings/apps/new> and fill it in:

| Field | Value |
| --- | --- |
| GitHub App name | `ai-os-factory`. Use exactly this name: the scripts trust only `ai-os-factory[bot]`. A different name means editing `app_bot` in `specs/repos.yaml`. |
| Homepage URL | `https://github.com/ai-os-org` |
| Webhook | untick **Active**. Every workflow runs on Actions events. |
| Repository permissions | Contents **Read & write** · Issues **Read & write** · Pull requests **Read** · Checks **Read** · Commit statuses **Read & write** · Metadata **Read** |
| Organization permissions | Projects **Read & write** |
| Where can this GitHub App be installed? | **Only on this account** |

Click **Create GitHub App**, then on the App's page:

1. Note the **App ID** and the **Client ID**.
2. Click **Generate a private key**. Your browser downloads a `.pem` file. Keep it out of every repo folder.
3. Click **Install App** → `ai-os-org` → **All repositories** → **Install**.

## 6. Give the App's key to GitHub and turn on the rulesets

```sh
BYPASS_ADMINS=1 ./admin/org-setup.sh app <APP_ID> <CLIENT_ID> ~/Downloads/ai-os-factory.*.private-key.pem
rm ~/Downloads/ai-os-factory.*.private-key.pem        # GitHub has the key now; don't keep a copy
```

The step stops unless the App is installed on **all** repositories. Then it:

- creates a `factory` environment on `specs`, `workspace` and `.github` that only `main` can use, and stores
  `FACTORY_APP_CLIENT_ID` (a variable) and `FACTORY_APP_KEY` (a secret) there
- turns on the rulesets:
  - `specs`, `workspace` and `e2e-tests` need a PR with 1 code-owner approval
  - the code repos need the `ci` check from GitHub Actions and the `factory/qa` status from the App
  - `.github` lets the App bypass its ruleset, so the nightly index can commit
- starts the first `repo-index` run

**Why `BYPASS_ADMINS=1`?** GitHub never lets you approve your own PR. While you're the only person in each team, this
lets org admins merge a PR without the approval. On the PR, tick **Merge without waiting for requirements to be met
(bypass rules)**. You still can't push to `main` directly. Once each team has a second member, run the step again without
`BYPASS_ADMINS=1`.

## 7. Check the result

```sh
gh run list -R ai-os-org/.github --workflow repo-index.yml -L 1        # should finish green
gh api repos/ai-os-org/workspace/rulesets -q '.[] | "\(.name) \(.enforcement)"'
gh api repos/ai-os-org/specs/environments -q '.environments[].name'   # factory
```

If `repo-index` fails, it names the repo whose `REPOSITORY.md` is missing or that it can't see. Fix that repo and run
it again with `gh workflow run repo-index.yml -R ai-os-org/.github`.

## 8. Set up your machine

Follow [Getting started](../README.md#getting-started) in the main README: clone `workspace` as `~/ai-os`, run
`./bootstrap.sh`, run `make smoke`, then start Claude Code or Codex there.

## 9. Dry run

Follow "Bootstrap → 8. Dry run" in the design with a toy PRD of two changes, the second depending on the first. Start
with `/factory:spec-prd toy`. Go through the specs, the order gate, checkpoint and resume, both QA gates, merge, sync,
revert and close-out. This is the first time the App-side pieces run for real. Confirm these, since only a real run
shows them:

- `/factory:` lists 14 skills in Claude Code, and `$factory:` lists them in Codex. If Codex doesn't, rename the skills
  `factory-<name>`.
- `.codex/hooks.json` loads (trust it in `/hooks`), and the Stop hook fires after a failed verify.
- The QA run sets `factory/qa` on each PR head as `ai-os-factory`, and a merge without it is refused.
- `verified-on-main` appears as added by `ai-os-factory[bot]`. Remove it and re-add it by hand: close-out should refuse
  until a fresh `request-qa.sh <id> --main` run labels it again.
- Cards move by themselves: Todo when the spec PR merges, then In Progress, QA, Ready to Merge, and Done when the
  archive PR merges.
>>>>>>> Stashed changes
