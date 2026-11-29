---
name: feature-pr
description: Push the feature branches and open or update one PR per touched repo
disable-model-invocation: true
---
Run `./scripts/open-prs.sh $(cat .factory/active-feature) --agent <claude|codex>` (whichever agent you are). If it warns that
local verify hasn't passed (exit 4), show the warning and ask the human whether to continue (`--anyway`). Show the PR URLs.
Next step: /factory:feature-qa.
