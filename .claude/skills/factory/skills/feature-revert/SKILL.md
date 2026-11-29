---
name: feature-revert
description: Undo a merged change — revert PRs, QA on them, merge, then verify main
argument-hint: [change-id]
disable-model-invocation: true
---
id = the argument after the skill name ($ARGUMENTS in Claude Code), else `cat .factory/active-feature`.
1. Confirm with the human that the change should be reverted, and why.
2. `./scripts/revert-feature.sh <id>` opens one revert/<id> PR per repo that merged a feature PR.
3. `./scripts/request-qa.sh <id> --revert` and `./scripts/qa-result.sh <id> --revert`; then `./scripts/merge-feature.sh <id> --revert`;
   then `./scripts/request-qa.sh <id> --main --revert` and `./scripts/qa-result.sh <id> --main --revert`.
4. On success the App removed verified-on-main and moved the card to QA Failed. To try again, /factory:feature-start the same card.
