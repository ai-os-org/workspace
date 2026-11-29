# Setting up ai-os-org (one time, an org owner)

The design's eight bootstrap steps, split into what `org-setup.sh` does and what only the GitHub UI can do.
Run everything from a clone of `workspace`; `<src>` is the folder holding the seven repo folders.

| # | Step | How |
| --- | --- | --- |
| 2 | Org Project "ai-os Delivery" with Status Todo, In Progress, QA, QA Failed, Ready to Merge, Done | `./admin/org-setup.sh project`, then put the printed number in `specs/repos.yaml` (`project_number`) |
| 2 | Project workflows "Item added → Todo" and "Item closed → Done" | **UI:** Project → ⋯ → Workflows. Give developers read access only |
| 3–6 | Create and push `specs`, `workspace`, `svc-*`, `web-app`, `e2e-tests`, `.github`; squash-only, auto-delete branches, push protection; teams `architects`, `product-leads`, `platform`, `qa`; labels | `VISIBILITY=public ./admin/org-setup.sh repos <src>` |
| 1 | GitHub App `ai-os-factory` | **UI**, below |
| 1, 3–6 | `factory` environments (main only) holding `FACTORY_APP_CLIENT_ID` / `FACTORY_APP_KEY`; every ruleset | `./admin/org-setup.sh app <app-id> <client-id> <key.pem>` |
| 6 | First index build | started by the `app` step; fix every repo it reports |
| 7 | Developer machines | `gh repo clone ai-os-org/workspace ~/ai-os && cd ~/ai-os && ./bootstrap.sh` |
| 8 | Dry run | below |

## Plan and visibility

On the **Free** plan, rulesets and deployment environments are enforced only on **public** repos. Either keep the repos
public (the default here) or move the org to Team before running `repos` with `VISIBILITY=private`. Without them, the
`factory/qa` gate and the main-only key are not enforced.

Rulesets require 1 code-owner approval on `specs`, `workspace` and `e2e-tests`; GitHub never lets you approve your own PR.
Until there's a second person per team, run the `app` step with `BYPASS_ADMINS=1` (org admins may merge through a PR
without the approval). Remove it (re-run without it) as soon as the teams have members.

## Create the GitHub App (step 1)

Org settings → Developer settings → GitHub Apps → New GitHub App:

- **Name** `ai-os-factory` (the scripts trust exactly `ai-os-factory[bot]`; another name means editing `app_bot` in
  `specs/repos.yaml`). **Homepage** the org URL. **Webhook**: untick Active — every workflow runs on Actions events.
- **Repository permissions:** Contents read & write · Issues read & write · Pull requests read · Checks read ·
  Commit statuses read & write · Metadata read. **Organization permissions:** Projects read & write.
- **Where can this App be installed:** only this account. Create it.
- Note the **App ID** and **Client ID**; generate a **private key** (.pem). Keep the key out of every repo; delete the
  local copy once `org-setup.sh app` has stored it.
- **Install App** → `ai-os-org` → **All repositories**.

## Dry run (step 8)

Follow "Bootstrap → 8. Dry run" in the design with a toy PRD of two changes, the second depending on the first.
Things to confirm that only a real run shows:

- `/factory:` lists 14 skills in Claude Code; `$factory:` does in Codex (else rename skills `factory-<name>`).
- `.codex/hooks.json` loads (trust it in `/hooks`) and the Stop hook fires after a failed verify.
- The QA run sets `factory/qa` on each PR head as `ai-os-factory`, and a hand-merge without it is refused.
- `verified-on-main` appears as `ai-os-factory[bot]`; remove and re-add it by hand, and close-out refuses until a
  fresh `request-qa.sh <id> --main` run relabels it.
