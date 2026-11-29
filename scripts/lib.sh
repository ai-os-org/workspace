# shellcheck shell=bash
# scripts/lib.sh — sourced by every local script, and by qa-e2e.yml for compose_ok. Mistake-catchers, not a boundary.
ORG=ai-os-org; ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd); cd "$ROOT" || exit 1; REPOS=repos/specs/repos.yaml
BOT=$(yq '.app_bot' "$REPOS" 2>/dev/null || echo 'ai-os-factory[bot]'); APP=${BOT%\[bot\]}
repos()     { yq '.repos[] | select(.kind != "specs") | .name' "$REPOS"; }          # merge order
dir_of()    { if [ "$1" = workspace ]; then echo .; else echo "repos/$1"; fi; }  # other repos live in repos/
reverse()   { sed '1!G;h;$!d'; }
me()        { gh api user -q .login; }
issue_of()  { gh issue list -R "$ORG/specs" --state all --label "change:$1" --author "app/$APP" --json number -q '.[0].number // empty'; }
change_of() { gh issue view "$1" -R "$ORG/specs" --json labels,author \
                -q "select(.author.login | test(\"^(app/)?$APP(\\\\[bot\\\\])?\$\")) | .labels[].name | select(startswith(\"change:\")) | ltrimstr(\"change:\")" | head -1; }
verified()  {   # verified <issue>: the App added verified-on-main and it hasn't been removed since
  [ "$(gh api "repos/$ORG/specs/issues/$1/events" --paginate | jq -rs --arg bot "$BOT" '
       [add[] | select((.event == "labeled" or .event == "unlabeled") and .label.name == "verified-on-main")] | last
       | if . != null and .event == "labeled" and .actor.login == $bot then "yes" else "no" end')" = yes ]; }
guard_factory() {   # tripwire: refuse to run with locally edited factory files
  git fetch -q origin main 2>/dev/null || { echo "note: offline — can't compare factory files with origin/main"; return 0; }
  git diff --quiet origin/main -- scripts .claude .codex .agents .github admin bootstrap.sh Makefile compose.yaml || {
    echo "STOP: factory files differ from origin/main. Change them through a reviewed PR to workspace."; exit 1; }; }
compose_ok() {      # allow-list: only these service keys, only named volumes without driver options, no secrets/configs
  docker compose config --format json | jq -e '
    ([.services[] | keys[]] - ["image","build","environment","env_file","depends_on","healthcheck","deploy","expose",
       "command","entrypoint","profiles","volumes","networks","restart","working_dir","user","labels"] | length == 0)
    and ([.services[].volumes[]? | select(.type != "volume")] | length == 0)
    and ([(.volumes // {})[] | select(.driver != null or .driver_opts != null or .external == true)] | length == 0)
    and ([.services[].build? | objects | keys[]] - ["context","dockerfile","target","args"] | length == 0)
    and (has("secrets") | not) and (has("configs") | not)' >/dev/null; }
