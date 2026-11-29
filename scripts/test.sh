#!/usr/bin/env bash
# usage: ./scripts/test.sh <repo> — a repo's unit tests, built and run inside its Dockerfile's `test` stage
set -euo pipefail; . "$(dirname "$0")/lib.sh"; r=${1:?repo}
case "$(yq ".repos[] | select(.name == \"$r\") | .kind" "$REPOS")" in service|frontend) ;; *) echo "$r has no unit-test stage"; exit 1 ;; esac
docker build --target test --progress plain "repos/$r"
