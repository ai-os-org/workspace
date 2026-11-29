---
name: feature-qa
description: Start the QA run on GitHub once the feature PRs are green, and wait for the App's verdict
disable-model-invocation: true
---
1. id = the argument after the skill name ($ARGUMENTS in Claude Code), else `cat .factory/active-feature`.
2. `./scripts/feature-status.sh <id>`: exit 1 = a PR is red (stop; fix, verify, /factory:feature-pr); exit 2 = still
   pending (wait with `gh pr checks <pr> -R ai-os-org/<repo> --watch`, then repeat).
3. `./scripts/request-qa.sh <id>`, then `./scripts/qa-result.sh <id>` until it reports (exit 3 = still running, call again).
4. The App has set factory/qa and moved the card. Passed → next /factory:feature-merge. Failed → show the run and its report,
   then the loop is fix → /factory:feature-verify → /factory:feature-pr → /factory:feature-qa.
   If QA refuses because a dependency isn't verified-on-main, say which one and stop.
