#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# scripts/checkpoint.sh: commit and push all work in progress, so you (or anyone) can resume it on another machine.
#
# usage: ./scripts/checkpoint.sh "<one-line handoff note>"        (run by /factory:checkpoint)
#
# What it saves depends on what's active on this machine (see .factory/):
#   - an active feature → specs and every repo the change touches, each on feat/<id>
#   - only an active PRD → specs, on spec/<prd>
# The handoff note becomes the commit message on the specs branch; /factory:resume shows it later.
#
# Safety: refuses to commit files that look like secrets, runs gitleaks on the commits before pushing them,
# and never force-pushes.
# exit: 0 saved (or nothing active), 1 stopped (a secret, a gitleaks finding, or a rejected push).
# -----------------------------------------------------------------------------
set -euo pipefail
note=${1:-no note}
. "$(dirname "$0")/lib.sh"
guard_factory

feature=$(cat .factory/active-feature 2>/dev/null || true)
prd=$(cat .factory/active-prd 2>/dev/null || true)
[ -n "$feature$prd" ] || { echo "Nothing active on this machine"; exit 0; }

host=$(hostname -s)
tag=${feature:-$prd}   # commits are titled "wip(<tag>): …"

# Paths that must never be committed (matched case-insensitively against every staged path):
#   .env  .env.local  .env.dev  .env.prod  .env.production  .env.staging  .env.test
#   *.pem  *.key  *.p12  *.pfx                 certificates and private keys
#   id_rsa*  id_ed25519*  id_ecdsa*            SSH keys
#   credentials  credentials.json
SECRET_PATHS='(^|/)(\.env(\.(local|dev|prod|production|staging|test))?|[^/]*\.(pem|key|p12|pfx)|id_(rsa|ed25519|ecdsa)[^/]*|credentials(\.json)?)$'

# save <repo> <branch>: commit everything in <repo> and push <branch>. Skips a repo that's on another branch.
save() {
  local repo=$1 branch=$2 dir base count scan scan_log
  dir=$(dir_of "$repo")
  if [ "$(git -C "$dir" branch --show-current)" != "$branch" ]; then
    echo "skip    $repo (not on $branch)"
    return 0
  fi

  # 1. Stage everything, but undo it all if a staged path looks like a secret.
  git -C "$dir" add -A
  if git -C "$dir" diff --cached --name-only | grep -Eiq "$SECRET_PATHS"; then
    git -C "$dir" reset -q
    die "STOP    $repo: a changed file looks like a secret — gitignore it, then re-run"
  fi

  # 2. Commit. specs always gets a commit, even an empty one, because its message carries the handoff note.
  if [ "$repo" = specs ]; then
    git -C "$dir" commit -q --allow-empty -m "wip($tag): $note [$host]"
  elif ! git -C "$dir" diff --cached --quiet; then
    git -C "$dir" commit -q -m "wip($tag): checkpoint [$host]"
  fi

  # 3. Compare with the branch on GitHub (or with the default branch on a first push); skip if there's nothing new.
  git -C "$dir" fetch -q origin
  if git -C "$dir" rev-parse -q --verify "origin/$branch" >/dev/null; then base="origin/$branch"; else base=origin/HEAD; fi
  # Count on its own line, so a range git can't resolve stops here: gitleaks would scan nothing and pass.
  count=$(git -C "$dir" rev-list --count "$base..HEAD") \
    || die "STOP    $repo: git can't resolve $base..HEAD — fetch, then re-run"
  if [ "$count" -eq 0 ]; then
    echo "skip    $repo (nothing new)"
    return 0
  fi

  # 4. Scan exactly the commits that are about to be pushed. With --exit-code 3 a finding exits 3, so any other
  #    failure means gitleaks couldn't scan (too old, bad flag, unreadable repo) and is never reported as a secret.
  scan=0
  scan_log=$(gitleaks git --no-banner --exit-code 3 --log-opts="$base..HEAD" "$dir" 2>&1 >/dev/null) || scan=$?
  case "$scan" in
    0) ;;
    3) die "STOP    $repo: gitleaks found a secret in the commits to push — remove it from history first" ;;
    *) printf '%s\n' "$scan_log" | tail -3
       die "STOP    $repo: gitleaks couldn't scan $repo (exit $scan) — install gitleaks 8.19 or later, then re-run" ;;
  esac

  # 5. A plain push. If GitHub rejects it, another machine pushed newer work, and /factory:resume sorts that out.
  git -C "$dir" push -q -u origin "$branch" \
    || die "STOP    $repo: push rejected — another machine has newer work. Run /factory:resume here first."
  echo "pushed  $repo  $branch  $(git -C "$dir" rev-parse --short HEAD)"
}

# Spec stage (a PRD, no feature yet): only the specs branch exists.
if [ -z "$feature" ]; then
  save specs "spec/$prd"
  exit 0
fi

# Feature stage: specs plus every repo the change touches.
for repo in specs $(change_repos "$feature"); do
  save "$repo" "feat/$feature"
done
./scripts/history.sh log "$feature" 6 "checkpoint from $host"
