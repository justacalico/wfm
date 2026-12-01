#!/bin/bash
set -euo pipefail

# Load per-project CI config (APP_NAME, APP_ID, GITHUB_REPO, GITLAB_PROJECT)
_CI_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
[ -f "$_CI_DIR/ci.env" ] && . "$_CI_DIR/ci.env"

# Trigger a GitHub Actions "Build and Release" workflow and block while
# streaming its output, so the GitLab job duration matches the GitHub run and
# the logs appear in GitLab as if it were a native runner.

REPO="${GITHUB_REPO:?set GITHUB_REPO in scripts/ci.env}"
WORKFLOW="build.yml"

REF="${1:-main}"
BUILD_ALL="${2:-true}"
CREATE_RELEASE="${3:-false}"
PUSH_REF="${4:-HEAD}"

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

PUSHED_SHA=""
if [ -n "$PUSH_REF" ]; then
  if [ "$PUSH_REF" = "HEAD" ] && [ -n "${CI_MERGE_REQUEST_SOURCE_BRANCH_NAME:-}" ]; then
    if [ -n "${CI_MERGE_REQUEST_SOURCE_BRANCH_SHA:-}" ]; then
      PUSH_REF="$CI_MERGE_REQUEST_SOURCE_BRANCH_SHA"
    elif [ -n "${CI_COMMIT_SHA:-}" ]; then
      PUSH_REF="$CI_COMMIT_SHA"
    else
      git remote add origin "https://gitlab.com/${CI_PROJECT_PATH}.git" 2>/dev/null || true
      git remote update origin 2>/dev/null || true
      PUSH_REF=$(git rev-parse --verify "refs/remotes/origin/$CI_MERGE_REQUEST_SOURCE_BRANCH_NAME" 2>/dev/null || git rev-parse HEAD)
    fi
  fi
  PUSHED_SHA=$(git rev-parse "$PUSH_REF^{commit}")
  git remote add github "git@github.com:$REPO.git" 2>/dev/null || true
  sh "$_CI_DIR/retry.sh" 5 git remote update github
  REMOTE_SHA=$(git rev-parse "refs/remotes/github/$REF" 2>/dev/null || true)
  if [ -n "$REMOTE_SHA" ] && [ "$REMOTE_SHA" != "$PUSHED_SHA" ] && git merge-base --is-ancestor "$PUSHED_SHA" "$REMOTE_SHA" 2>/dev/null; then
    echo "GitHub $REF at $REMOTE_SHA already contains $PUSHED_SHA, skipping push"
    PUSHED_SHA="$REMOTE_SHA"
  else
    echo "Pushing $PUSHED_SHA to GitHub branch $REF..."
    sh "$_CI_DIR/retry.sh" 5 git push -f github "$PUSHED_SHA:refs/heads/$REF"
  fi
fi

update_comment() {
  [ -n "${CI_MERGE_REQUEST_IID:-}" ] || return 0
  "$BASE_DIR/scripts/mr-pipeline-comment.sh" "$@" || {
    echo "Warning: MR comment update failed, continuing build" >&2
    return 0
  }
}

# Post the initial "in progress" MR comment.
update_comment start

MERGE_REQUEST_ID="${CI_MERGE_REQUEST_IID:-}"
MERGE_REQUEST_URL="${CI_MERGE_REQUEST_URL:-}"
if [ -n "$MERGE_REQUEST_ID" ] && [ -z "$MERGE_REQUEST_URL" ]; then
  MERGE_REQUEST_URL="${CI_SERVER_URL:-https://gitlab.com}/${CI_PROJECT_PATH}/-/merge_requests/${MERGE_REQUEST_ID}"
fi

echo "Triggering GitHub workflow: $WORKFLOW @ $REF (build_all=$BUILD_ALL, create_release=$CREATE_RELEASE, merge_request_id=$MERGE_REQUEST_ID, merge_request_url=$MERGE_REQUEST_URL)"

# Find the run created for the commit we pushed, so each pipeline watches
# its own run instead of whatever happens to be newest on the branch.
LOOKUP_SHA="${PUSHED_SHA:-$(git rev-parse "$REF^{commit}" 2>/dev/null || git rev-parse "origin/$REF^{commit}" 2>/dev/null || true)}"
if [ -z "$LOOKUP_SHA" ]; then
  echo "Could not resolve commit for $REF" >&2
  update_comment finish failure
  exit 1
fi

# A run for this exact commit may already be in flight (duplicate pipelines,
# retried jobs). Watching it beats dispatching a second run that cancels the
# first via the workflow's concurrency group.
RUN_ID=$(gh api --method GET "repos/$REPO/actions/workflows/$WORKFLOW/runs" \
  -f "head_sha=$LOOKUP_SHA" -f "event=workflow_dispatch" -f "branch=$REF" -f per_page=10 \
  -q '.workflow_runs[] | select(.status != "completed") | .id' 2>/dev/null | head -n1 || true)
if [ -n "${RUN_ID:-}" ]; then
  echo "Reusing in-progress GitHub run $RUN_ID for $LOOKUP_SHA"
else
  # Record the dispatch time (minus a clock-skew margin) so the run lookup can
  # ignore older runs for the same commit.
  TRIGGER_TS=$(date -u -d "@$(( $(date +%s) - 120 ))" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u +%Y-%m-%dT%H:%M:%SZ)
  if ! sh "$_CI_DIR/retry.sh" 4 gh workflow run "$WORKFLOW" -R "$REPO" --ref "$REF" \
    -F build_all="$BUILD_ALL" \
    -F create_release="$CREATE_RELEASE" \
    -F merge_request_id="$MERGE_REQUEST_ID" \
    -F merge_request_url="$MERGE_REQUEST_URL"; then
    echo "Failed to trigger GitHub workflow" >&2
    update_comment finish failure
    exit 1
  fi

  RUN_ID=$("$BASE_DIR/scripts/watch-github-run.sh" find --sha "$LOOKUP_SHA" --event workflow_dispatch --branch "$REF" --since "$TRIGGER_TS" || true)

  if [ -z "${RUN_ID:-}" ]; then
    echo "Could not find GitHub run for $REF" >&2
    update_comment finish failure
    exit 1
  fi
fi

export RUN_ID
update_comment update

if ! "$BASE_DIR/scripts/watch-github-run.sh" "$RUN_ID"; then
  FINAL_CONCLUSION=$(gh api "repos/$REPO/actions/runs/$RUN_ID" -q '.conclusion' 2>/dev/null || true)
  [ -n "$FINAL_CONCLUSION" ] && [ "$FINAL_CONCLUSION" != "null" ] || FINAL_CONCLUSION="failure"
  update_comment finish "$FINAL_CONCLUSION"
  exit 1
fi

update_comment finish success
