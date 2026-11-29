#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# scripts/test.sh: run a repo's unit tests inside Docker.
#
# usage: ./scripts/test.sh <repo>        (used by agents while implementing, and by verify.sh)
#
# The tests run in the `test` stage of the repo's Dockerfile, so nothing runs directly on the host.
# Only repos of kind service or frontend have one.
# -----------------------------------------------------------------------------
set -euo pipefail
. "$(dirname "$0")/lib.sh"
repo=${1:?repo}

case "$(yq ".repos[] | select(.name == \"$repo\") | .kind" "$REPOS")" in
  service|frontend) ;;
  *) die "$repo has no unit-test stage" ;;
esac
docker build --target test --progress plain "repos/$repo"
