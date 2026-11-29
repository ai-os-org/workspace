---
name: spec-plan
description: Stage 2 — split an agreed PRD into ordered OpenSpec changes within the factory's size limits
argument-hint: [prd-id]
disable-model-invocation: true
---
1. prd = the argument after the skill name ($ARGUMENTS in Claude Code), else `cat .factory/active-prd`. Read briefs/<prd>/prd.md, repos/specs/repos.yaml, REPOS.md.
2. Propose the split using repos/specs/GUARDRAILS.md ("Splitting a PRD"): shippable slices, contracts first, risky work alone,
   ≤ 25 tasks, ≤ 6 groups, ≤ 40 KB each. A change needing new env vars or seed data lists `workspace` in its repos.
3. Write briefs/<prd>/plan.yaml (id <prd>-<n>-<slug>, ≤ 43 chars; goal; repos; depends_on) from repos/specs/templates/plan.yaml and agree it with the human.
4. For each change, use openspec-propose to create openspec/changes/<id>/; set goal, x-prd, x-order, x-depends-on, x-repos in its .openspec.yaml.
   A delta spec for a capability not yet in repos/specs/openspec/specs/ starts with "## Purpose" (≥ 50 characters).
   Every "#### Scenario: <title>" needs a Playwright test tagged @<id>/<title in kebab-case> in the e2e-tests task group.
5. Run `./repos/specs/scripts/spec-check.sh <prd>` until every change is ok. Commit on spec/<prd> with `./scripts/git.sh specs ...`.
6. `./scripts/history.sh log <prd> 2 "planned <N> changes"`. Next step: /factory:spec-pr <prd>.
