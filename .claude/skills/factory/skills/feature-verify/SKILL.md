---
name: feature-verify
description: Advisory local run — unit tests, the full Compose stack and the e2e suite, all in containers
disable-model-invocation: true
---
Run `./scripts/verify.sh $(cat .factory/active-feature)` with a command timeout of at least 30 minutes. Read only the JSON
report and the logs it names. Fix and re-run until it passes, or explain to the human why not. It also reports scenarios
that have no tagged test. Local verify is advisory: QA on GitHub is the gate, but a local pass saves a QA round.
