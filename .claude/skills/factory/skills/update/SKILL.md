---
name: update
description: Bring this machine up to date with GitHub — workspace, specs and every repo. Run at the start and at the end of a session
disable-model-invocation: true
---
1. Run `./scripts/update.sh`. It pulls workspace first and re-runs itself if the scripts changed. Then, in specs and every
   catalog repo, it:
   - fast-forwards the default branch, checked out or not
   - clones repos the catalog gained
   - switches off feature branches whose PRs merged, and deletes them locally
   - clears the active feature once its card is closed
   - refreshes REPOS.md
2. It never discards, stashes, rebases or force-updates anything. A `keep` line means it left that repo alone on purpose.
   Repeat those lines to the human and don't try to "fix" them yourself:
   - uncommitted work: leave it
   - a feature branch behind main: /factory:feature-sync
   - commits on main that aren't on GitHub: ask the human
3. If it prints `run ./bootstrap.sh`, tell the human. Bootstrap is theirs to run, and after it they restart the agent.
4. Summarise in 2–4 lines: what was pulled, cleaned or cloned, what was kept, and the active feature if there is one.
