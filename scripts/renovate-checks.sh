#!/usr/bin/env bash
# Waits until every check run and commit status on a commit has finished, then
# prints one "name<TAB>conclusion" line each and exits 0 if they all passed,
# 1 if one failed, 2 on timeout. Used by .github/workflows/renovate-claude.yml.
#
# usage: renovate-checks.sh <sha> [min-checks]
#   min-checks  keep waiting until at least this many checks exist (for
#               workflows that were just dispatched and haven't registered yet)
# env: GH_TOKEN, GITHUB_REPOSITORY, IGNORE (regex of check names to skip),
#      TIMEOUT (seconds, default 3600)
set -euo pipefail

sha=$1
min=${2:-0}
ignore=${IGNORE:-'^$'}
deadline=$((SECONDS + ${TIMEOUT:-3600}))

# let workflows started by the same event register their checks
sleep 20

while :; do
  # latest run per check name (a re-run adds a new check run with the same name)
  runs=$(gh api --paginate "repos/$GITHUB_REPOSITORY/commits/$sha/check-runs?per_page=100" --jq '.check_runs[]' |
    jq -sc --arg re "$ignore" '
      [ .[] | select(.name | test($re) | not) ]
      | group_by(.name) | map(max_by(.started_at))
      | map({name, state: (if .status == "completed" then .conclusion else "pending" end)})')
  statuses=$(gh api "repos/$GITHUB_REPOSITORY/commits/$sha/status" --jq '[.statuses[] | {name: .context, state}]')
  all=$(jq -nc --argjson a "$runs" --argjson b "$statuses" '$a + $b')

  pending=$(jq '[.[] | select(.state == "pending" or .state == "queued" or .state == "in_progress")] | length' <<<"$all")
  count=$(jq length <<<"$all")
  jq -r '.[] | "\(.name)\t\(.state)"' <<<"$all" >"${TMPDIR:-/tmp}/renovate-checks.$$"

  if ((pending == 0 && count >= min)); then
    cat "${TMPDIR:-/tmp}/renovate-checks.$$"
    jq -e 'all(.[]; .state == "success" or .state == "skipped" or .state == "neutral")' <<<"$all" >/dev/null
    exit $?
  fi
  if ((SECONDS > deadline)); then
    cat "${TMPDIR:-/tmp}/renovate-checks.$$"
    echo "timed out waiting for checks on $sha" >&2
    exit 2
  fi
  sleep 20
done
