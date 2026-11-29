---
name: spec-pr
description: Stage 3 — check the PRD's changes and open (or update) the spec PR
argument-hint: [prd-id]
disable-model-invocation: true
---
1. prd = the argument after the skill name ($ARGUMENTS in Claude Code), else `cat .factory/active-prd`.
2. Run `./scripts/open-spec-pr.sh <prd>` and show the PR URL. If spec checks fail, show which and go back to /factory:spec-plan.
3. Tell the human: CI repeats the checks; code owners merge; the App then creates one Todo card per change, in plan order.
