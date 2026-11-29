# factory — ai-os software factory skills

Fourteen user-invoked skills that drive the ai-os delivery flow from `~/ai-os`, for Claude Code (`/factory:<name>`) and
Codex (`$factory:<name>`). Specs: `spec-prd`, `spec-plan`, `spec-pr`. Build: `feature-start`, `feature-verify`, `feature-pr`,
`feature-qa`, `feature-merge`, `feature-closeout`. Recovery: `feature-sync`, `feature-revert`. Any time: `update` (start and end of a session), `checkpoint`, `resume`.
Each skill is short: the scripts in `~/ai-os/scripts` do the work, and the factory App on GitHub owns every gate.
None of them run on their own (`disable-model-invocation`, `allow_implicit_invocation: false`).
