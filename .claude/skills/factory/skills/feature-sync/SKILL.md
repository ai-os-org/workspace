---
name: feature-sync
description: Bring main into the active change's feature branches
disable-model-invocation: true
---
1. Run `./scripts/sync-main.sh $(cat .factory/active-feature)`. It merges origin/<default> into feat/<id> in specs and every
   touched repo, and stops at the first conflict with the file list.
2. On a conflict: resolve the files, `./scripts/git.sh <repo> add <files>`, `./scripts/git.sh <repo> commit --no-edit`, then
   run the script again. Never discard the other side's changes without asking the human.
3. Then /factory:feature-verify → /factory:feature-pr → /factory:feature-qa: the new heads need QA again.
