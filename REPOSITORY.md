---
name: workspace
kind: workspace
owner: platform
summary: The ~/ai-os meta-repo — factory scripts and skills, agent adapters, Compose stack and the QA workflow
docs: [AGENTS.md, README.md, admin/README.md]
---
Clone as `~/ai-os` and run `./bootstrap.sh`. Holds `compose.yaml` (the stack QA runs), `env/` and `seed/` (the only paths a
feature may change), the `factory` skills plugin for Claude Code and Codex, and `.github/workflows/qa-e2e.yml`.
