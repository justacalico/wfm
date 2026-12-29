#!/bin/bash
set -euo pipefail

WORKFLOW="platform-build.yml"
REF="${GITHUB_REF_NAME:?GITHUB_REF_NAME is required}"
SHA="${GITHUB_SHA:?GITHUB_SHA is required}"
REPO="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is required}"
CALLER_RUN_ID="${GITHUB_RUN_ID:?GITHUB_RUN_ID is required}"
VERSION="${VERSION:?VERSION is required}"
TITLE="platform-$CALLER_RUN_ID"

TRIGGER_TS=$(date -u -d "@$(( $(date +%s) - 120 ))" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u +%Y-%m-%dT%H:%M:%SZ)
dispatch_out=$(gh workflow run "$WORKFLOW" -R "$REPO" --ref "$REF" \
  -f "version=$VERSION" \
  -f "caller_run_id=$CALLER_RUN_ID" \
  -f "sha=$SHA")
if [ -n "$dispatch_out" ]; then
  printf '%s\n' "$dispatch_out"
fi
echo "Triggered $WORKFLOW for $REF"

run_id=""
if [[ "$dispatch_out" =~ actions/runs/([0-9]+) ]]; then
  run_id="${BASH_REMATCH[1]}"
fi

if [ -z "$run_id" ]; then
  for _ in {1..60}; do
    sleep 5
    runs=$(gh api --method GET "repos/$REPO/actions/workflows/$WORKFLOW/runs?event=workflow_dispatch&per_page=20" 2>/dev/null || true)
    if [ -n "$runs" ]; then
      run_id=$(printf '%s' "$runs" | jq -r --arg since "$TRIGGER_TS" --arg title "$TITLE" --arg sha "$SHA" --arg ref "$REF" \
        '[.workflow_runs[] | select(
          .created_at >= $since
          and (.display_title == $title or .name == $title)
          and (.head_sha == $sha or .head_branch == $ref)
        ) | .id] | first // empty')
    fi
    if [ -n "$run_id" ]; then
      break
    fi
  done
fi

if [ -z "$run_id" ]; then
  echo "Could not find the dispatched platform build run" >&2
  exit 1
fi

echo "run_id=$run_id" >> "$GITHUB_OUTPUT"
echo "Watching platform build run $run_id"

last=""
while :; do
  meta=$(gh api "repos/$REPO/actions/runs/$run_id" 2>/dev/null || true)
  if [ -z "$meta" ]; then
    sleep 10
    continue
  fi
  status=$(printf '%s' "$meta" | jq -r '.status // empty')
  conclusion=$(printf '%s' "$meta" | jq -r '.conclusion // empty')
  url=$(printf '%s' "$meta" | jq -r '.html_url // empty')
  if [ "$status" != "$last" ]; then
    echo "Platform build run $run_id: $status${conclusion:+ ($conclusion)}"
    [ -n "$url" ] && echo "$url"
    last="$status"
  fi
  if [ "$status" = "completed" ]; then
    break
  fi
  sleep 30
done

attempt=$(printf '%s' "$meta" | jq -r '.run_attempt // 1')
jobs_file=$(mktemp)
trap 'rm -f "$jobs_file"' EXIT
gh api "repos/$REPO/actions/runs/$run_id/attempts/$attempt/jobs?per_page=100" > "$jobs_file"
python3 scripts/check-release-jobs.py "$jobs_file"
