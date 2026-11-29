---
name: checkpoint
description: Push all work in progress with a handoff note, so /factory:resume can continue on any machine
disable-model-invocation: true
---
1. Finish the current edit so the code builds; make sure tasks.md ticks match what's done.
2. Write a one-line handoff note: done, next, failing (or use the argument after the skill name, $ARGUMENTS in Claude Code).
3. `./scripts/checkpoint.sh "<note>"`. On STOP: a secret-looking file → name it and stop; push rejected → another machine
   has newer work, so run /factory:resume first.
