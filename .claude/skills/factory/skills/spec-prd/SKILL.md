---
name: spec-prd
description: Stage 1 — create or refine a product brief and PRD with the human, from the specs templates
argument-hint: [prd-id]
disable-model-invocation: true
---
1. prd = the argument after the skill name ($ARGUMENTS in Claude Code): a short kebab-case id. Ask if missing.
2. `./scripts/git.sh specs fetch origin`, then `./scripts/git.sh specs switch spec/<prd>`, or if it doesn't exist
   `./scripts/git.sh specs switch -c spec/<prd> origin/main`. Run `./scripts/history.sh log <prd> 1 "started"` (it records the active PRD).
3. Fill repos/specs/briefs/<prd>/brief.md from repos/specs/templates/brief.md WITH the human. Never invent facts; leave TODOs.
4. Fill repos/specs/briefs/<prd>/prd.md from repos/specs/templates/prd.md the same way (numbered SHALL requirements, GIVEN/WHEN/THEN scenarios).
5. Ask the human to confirm, then `./scripts/git.sh specs add briefs/<prd>` and `./scripts/git.sh specs commit -m "..."`.
6. `./scripts/history.sh log <prd> 1 "brief + PRD drafted"`. Next step: /factory:spec-plan <prd>.
