---
name: feature-closeout
description: Archive a change that is verified on main and close its issue through the archive PR
argument-hint: [change-id]
disable-model-invocation: true
---
id = the argument after the skill name ($ARGUMENTS in Claude Code), else `cat .factory/active-feature`.
Run `./scripts/closeout-feature.sh <id>`. It refuses until the App has labelled the issue verified-on-main. Show the archive PR
URL; a specs code owner approves it and the card moves to Done. Re-running is safe.
