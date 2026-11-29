---
name: feature-merge
description: Merge a Ready-to-Merge change in dependency order, then verify it on main
argument-hint: [change-id]
disable-model-invocation: true
---
id = the argument after the skill name ($ARGUMENTS in Claude Code), else `cat .factory/active-feature`.
1. `./scripts/merge-feature.sh <id>`. GitHub refuses any PR without a green factory/qa on its head; the script says which
   and why. Re-running skips merged PRs.
2. When all are merged: `./scripts/request-qa.sh <id> --main`, then `./scripts/qa-result.sh <id> --main` until it reports.
3. Passed → the App labelled the issue verified-on-main; next /factory:feature-closeout. Failed → main is broken: tell the
   human now, link the run, and offer a fix-forward (/factory:feature-start on the same card) or /factory:feature-revert.
