#!/bin/bash
set -euo pipefail

# Load per-project CI config (APP_NAME, APP_ID, GITHUB_REPO, GITLAB_PROJECT)
_CI_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
[ -f "$_CI_DIR/ci.env" ] && . "$_CI_DIR/ci.env"

# Find and watch a GitHub Actions run, exiting 0 only when it concludes
# "success". Any other conclusion fails the calling job so the GitLab
# pipeline reflects the GitHub build result.
#
# Usage:
#   watch-github-run.sh find --sha <commit> [--event <event>] [--branch <branch>] [--since <iso8601>]
#       Poll until a matching run appears and print its run id.
#   watch-github-run.sh <run_id>
#       Watch an existing run until it finishes.

REPO="${GITHUB_REPO:?set GITHUB_REPO in scripts/ci.env}"
WORKFLOW="build.yml"

find_run() {
  local sha="$1" event="$2" branch="$3" since="$4" run_id="" runs=""
  local -a args=(-f "head_sha=$sha" -f per_page=10)
  [ -n "$event" ] && args+=(-f "event=$event")
  [ -n "$branch" ] && args+=(-f "branch=$branch")

  echo "Looking for GitHub run (sha=$sha event=${event:-any})..." >&2
  for _ in {1..60}; do
    sleep 5
    runs=$(gh api --method GET "repos/$REPO/actions/workflows/$WORKFLOW/runs" "${args[@]}" \
      -q '.workflow_runs[] | "\(.id) \(.created_at)"' 2>/dev/null || true)
    if [ -n "$since" ]; then
      # Skip runs created before the trigger so a stale run for the same
      # commit is not picked up while the new one is still registering.
      run_id=$(printf '%s\n' "$runs" | awk -v s="$since" '$2 >= s {print $1; exit}')
    else
      run_id=$(printf '%s\n' "$runs" | awk 'NR == 1 {print $1}')
    fi
    if [ -n "$run_id" ]; then
      echo "$run_id"
      return 0
    fi
  done
  return 1
}

# The newest run on the same branch+event created after $1, if any. When the
# workflow's concurrency group cancels an in-flight run, the replacement is
# the run the caller actually cares about.
superseding_run() {
  local run_id="$1" meta="" branch="" event="" created=""
  meta=$(gh api "repos/$REPO/actions/runs/$run_id" -q '[.head_branch // "", .event // "", .created_at // ""] | @tsv' 2>/dev/null || true)
  branch=$(printf '%s\n' "$meta" | cut -f1)
  event=$(printf '%s\n' "$meta" | cut -f2)
  created=$(printf '%s\n' "$meta" | cut -f3)
  [ -n "$branch" ] && [ -n "$created" ] || return 0
  local -a args=(-f "branch=$branch" -f per_page=10)
  [ -n "$event" ] && args+=(-f "event=$event")
  gh api --method GET "repos/$REPO/actions/workflows/$WORKFLOW/runs" "${args[@]}" \
    -q ".workflow_runs[] | select(.id != $run_id and .created_at > \"$created\") | .id" 2>/dev/null | head -n1
}

watch_run() {
  local run_id="$1" conclusion="" next="" follows=0 attempt status="" last=""
  echo "Watching GitHub run $run_id..."
  while :; do
    conclusion=""
    for attempt in 1 2 3; do
      # Poll the run status directly instead of `gh run watch`, which
      # reprints the whole job tree on every refresh and exhausts both the
      # GitLab 4 MB log limit and the GitHub API rate limit on long builds.
      conclusion=$(gh api "repos/$REPO/actions/runs/$run_id" \
        -q '.status + "/" + (.conclusion // "")' 2>/dev/null || true)
      if [ -n "$conclusion" ]; then
        break
      fi
      echo "GitHub API request failed (attempt $attempt), retrying..." >&2
      sleep 10
    done

    status=${conclusion%%/*}
    conclusion=${conclusion#*/}

    if [ "$status" != "$last" ]; then
      echo "GitHub run $run_id: $status${conclusion:+ ($conclusion)}"
      last="$status"
    fi

    case "$status" in
      completed)
        : # handled below
        ;;
      *)
        sleep 30
        continue
        ;;
    esac

    case "$conclusion" in
      success)
        return 0
        ;;
      cancelled)
        next=$(superseding_run "$run_id" || true)
        if [ -n "$next" ] && [ "$follows" -lt 5 ]; then
          follows=$((follows + 1))
          echo "GitHub run $run_id was cancelled, superseded by run $next; following it" >&2
          run_id="$next"
          last=""
          continue
        fi
        echo "GitHub run $run_id concluded: cancelled" >&2
        return 1
        ;;
      failure | timed_out | startup_failure | action_required | stale | skipped | neutral)
        echo "GitHub run $run_id concluded: $conclusion" >&2
        return 1
        ;;
      *)
        echo "Could not determine conclusion for GitHub run $run_id" >&2
        return 1
        ;;
    esac
  done
}

case "${1:-}" in
  find)
    shift
    SHA=""
    EVENT=""
    BRANCH=""
    SINCE=""
    while [ $# -gt 0 ]; do
      case "$1" in
        --sha)
          SHA="$2"
          shift 2
          ;;
        --event)
          EVENT="$2"
          shift 2
          ;;
        --branch)
          BRANCH="$2"
          shift 2
          ;;
        --since)
          SINCE="$2"
          shift 2
          ;;
        *)
          echo "Unknown option: $1" >&2
          exit 1
          ;;
      esac
    done
    [ -n "$SHA" ] || {
      echo "find requires --sha" >&2
      exit 1
    }
    find_run "$SHA" "$EVENT" "$BRANCH" "$SINCE"
    ;;
  "")
    echo "Usage: watch-github-run.sh find --sha <commit> [--event <event>] [--branch <branch>] [--since <iso8601>]" >&2
    echo "       watch-github-run.sh <run_id>" >&2
    exit 1
    ;;
  *)
    watch_run "$1"
    ;;
esac
