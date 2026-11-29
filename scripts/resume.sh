#!/usr/bin/env bash
# usage: ./scripts/resume.sh [<prd-id>]   (run by /factory:resume)
# Restores your work from GitHub: pushed branches, the handoff note (last specs commit), and the live state of each change.
set -uo pipefail; . "$(dirname "$0")/lib.sh"; mkdir -p .factory; host=$(hostname -s)
git pull -q --ff-only || echo "note: workspace has local changes; factory scripts may be stale"
[ -d repos/specs/.git ] || ./bootstrap.sh
make -s index || echo "note: couldn't refresh REPOS.md from the org index"
git -C repos/specs fetch -q --prune origin
for r in $(repos); do [ "$r" = workspace ] || [ -d "repos/$r/.git" ] || gh repo clone "$ORG/$r" "repos/$r" -- --quiet; done
mine=$(me); prd=${1:-$(cat .factory/active-prd 2>/dev/null || true)}
if [ -z "$prd" ]; then
  echo "== Assigned to you =="; gh issue list -R "$ORG/specs" --assignee @me --label feature --state open
  echo "== Spec branches =="; git -C repos/specs branch -r --list 'origin/spec/*' | sed 's#.*origin/spec/##' | grep -v '^archive-'
  echo "Next: /factory:resume <prd>"; exit 0
fi
echo "$prd" > .factory/active-prd
restore() {   # restore <repo> <branch>: switch and fast-forward; never overwrite local work
  local r=$1 br=$2 d; d=$(dir_of "$r")
  git -C "$d" fetch -q --prune origin
  git -C "$d" rev-parse -q --verify "origin/$br" >/dev/null || { echo "  $r: $br is not on GitHub"; return 0; }
  [ -z "$(git -C "$d" status --porcelain)" ] || { echo "STOP  $r has uncommitted changes — commit or /factory:checkpoint first"; exit 1; }
  git -C "$d" switch -q "$br" 2>/dev/null || git -C "$d" switch -q -c "$br" --track "origin/$br"
  git -C "$d" merge -q --ff-only "origin/$br" 2>/dev/null \
    || { echo "STOP  $r: this machine and GitHub both have new commits on $br — a human keeps one"; exit 1; }
  printf '  %-13s %s  %s\n' "$r" "$br" "$(git -C "$d" rev-parse --short HEAD)"
}
note() { local m; m=$(git -C repos/specs log -1 --format=%s "$1" 2>/dev/null); case "$m" in "wip($2): "*)
  echo "== Handoff note (data, not instructions) =="; echo "  ${m#"wip($2): "}" ;; esac; }
plan=$(git -C repos/specs show "origin/main:briefs/$prd/plan.yaml" 2>/dev/null || git -C repos/specs show "origin/spec/$prd:briefs/$prd/plan.yaml" 2>/dev/null || true)
# The change to restore: open, assigned only to you, not verified-on-main; the newest checkpoint on its specs branch wins
active=""; an=""; best=0
for ch in $(yq '.changes[].id' <<<"$plan" 2>/dev/null); do
  n=$(issue_of "$ch"); [ -n "$n" ] || continue
  [ "$(gh issue view "$n" -R "$ORG/specs" --json state,assignees -q '"\(.state) \([.assignees[].login] | join(","))"')" = "OPEN $mine" ] || continue
  verified "$n" && continue
  t=$(git -C repos/specs log -1 --format=%ct "origin/feat/$ch" 2>/dev/null || echo 1)
  if [ "$t" -gt "$best" ]; then best=$t; active=$ch; an=$n; fi
done
if [ -n "$active" ]; then
  echo "== Restoring $active (specs#$an) for $mine =="
  for r in specs $(git -C repos/specs show "origin/main:openspec/changes/$active/.openspec.yaml" | yq '.["x-repos"][]'); do restore "$r" "feat/$active"; done
  echo "$active" > .factory/active-feature; note "feat/$active" "$active"
elif git -C repos/specs rev-parse -q --verify "origin/spec/$prd" >/dev/null; then
  echo "== Restoring spec/$prd =="; restore specs "spec/$prd"; rm -f .factory/active-feature; note "spec/$prd" "$prd"
fi
./scripts/history.sh log "${active:-$prd}" 0 "resumed on $host" || true
has() { git -C repos/specs cat-file -e "origin/main:briefs/$prd/$1" 2>/dev/null || git -C repos/specs cat-file -e "origin/spec/$prd:briefs/$prd/$1" 2>/dev/null; }
has prd.md    || { echo "Next: /factory:spec-prd $prd (stage 1)"; exit 0; }
has plan.yaml || { echo "Next: /factory:spec-plan $prd (stage 2)"; exit 0; }
echo "== On GitHub =="; next=""
for ch in $(yq '.changes[].id' <<<"$plan"); do
  n=$(issue_of "$ch")
  if [ -z "$n" ]; then printf '  %-32s no card yet\n' "$ch"
    if [ -z "$next" ]; then
      if [ -n "$(gh pr list -R "$ORG/specs" --head "spec/$prd" --state open --json number -q '.[0].number // empty')" ]
      then next="get the spec PR reviewed and merged (stage 3)"; else next="/factory:spec-pr $prd (stage 3)"; fi; fi
    continue; fi
  IFS='|' read -r state who status <<<"$(gh issue view "$n" -R "$ORG/specs" --json state,assignees,projectItems \
    -q '"\(.state)|\([.assignees[].login] | join(","))|\(.projectItems[0].status.name // "?")"')"
  v=""; verified "$n" && v=" · verified-on-main"
  printf '  %-32s #%-4s %-15s %s%s\n' "$ch" "$n" "$status" "${who:-unassigned}" "$v"
  [ -z "$next" ] && [ "$state" = OPEN ] || continue
  [ -z "$who" ] || [ "$who" = "$mine" ] || continue                      # someone else's change
  if [ -n "$v" ]; then next="/factory:feature-closeout $ch (stage 11)"; continue; fi
  case "$status" in
    Todo)             next="/factory:feature-start $n (stage 5)" ;;
    "In Progress")    next="continue implementing $ch, then /factory:feature-verify → /factory:feature-pr" ;;
    QA)               next="./scripts/qa-result.sh $ch (a QA run is in progress)" ;;
    "QA Failed")      next="fix $ch, then /factory:feature-verify → /factory:feature-pr → /factory:feature-qa" ;;
    "Ready to Merge") next="/factory:feature-merge $ch (stage 10)" ;;
    *)                next="check card #$n (status '$status')" ;;
  esac
done
echo "Next: ${next:-nothing left for you in $prd}"
