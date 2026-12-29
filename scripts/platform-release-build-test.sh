#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin"

cat >"$TMP/bin/gh" <<'SH'
#!/bin/bash
set -euo pipefail
args="$*"
if [ "${1:-}" = workflow ] && [ "${2:-}" = run ]; then
  if [ "${GH_PRINT_RUN_URL:-}" = 1 ]; then
    echo "https://github.com/owner/repo/actions/runs/123"
  fi
  exit 0
fi
if [ "${1:-}" = api ]; then
  case "$args" in
    *actions/workflows/platform-build.yml/runs*)
      cat "$RUNS_FIXTURE"
      exit 0
      ;;
    *actions/runs/123/attempts/1/jobs*)
      cat "$JOBS_FIXTURE"
      exit 0
      ;;
    *actions/runs/123*)
      printf '{"status":"completed","conclusion":"failure","html_url":"https://example.test/run","run_attempt":1}'
      exit 0
      ;;
  esac
fi
echo "unexpected gh invocation: $args" >&2
exit 1
SH

cat >"$TMP/bin/sleep" <<'SH'
#!/bin/sh
exit 0
SH
chmod +x "$TMP/bin/gh" "$TMP/bin/sleep"

cat >"$TMP/empty-runs.json" <<'JSON'
{"workflow_runs":[]}
JSON

cat >"$TMP/tag-runs.json" <<'JSON'
{"workflow_runs":[{"id":123,"created_at":"2099-01-01T00:00:00Z","head_branch":"v1.2.3","head_sha":"0123456789abcdef","display_title":"chore(version): v1.2.3","name":"platform-456"}]}
JSON

cat >"$TMP/missing.json" <<'JSON'
{"jobs":[
{"name":"Build android","conclusion":"success","steps":[{"conclusion":"success"}],"runner_id":1,"runner_name":"runner"},
{"name":"Build ios","conclusion":"cancelled","steps":[],"runner_id":0,"runner_name":""},
{"name":"Desktop app linux-x86_64","conclusion":"success","steps":[{"conclusion":"success"}],"runner_id":1,"runner_name":"runner"},
{"name":"Desktop app linux-aarch64","conclusion":"success","steps":[{"conclusion":"success"}],"runner_id":1,"runner_name":"runner"},
{"name":"Desktop app macos-arm64","conclusion":"cancelled","steps":[],"runner_id":0,"runner_name":""},
{"name":"Desktop app windows-x64","conclusion":"success","steps":[{"conclusion":"success"}],"runner_id":1,"runner_name":"runner"}
]}
JSON

cat >"$TMP/failed.json" <<'JSON'
{"jobs":[
{"name":"Build android","conclusion":"success","steps":[{"conclusion":"success"}],"runner_id":1,"runner_name":"runner"},
{"name":"Build ios","conclusion":"failure","steps":[{"conclusion":"failure"}],"runner_id":1,"runner_name":"runner"},
{"name":"Desktop app linux-x86_64","conclusion":"success","steps":[{"conclusion":"success"}],"runner_id":1,"runner_name":"runner"},
{"name":"Desktop app linux-aarch64","conclusion":"success","steps":[{"conclusion":"success"}],"runner_id":1,"runner_name":"runner"},
{"name":"Desktop app macos-arm64","conclusion":"success","steps":[{"conclusion":"success"}],"runner_id":1,"runner_name":"runner"},
{"name":"Desktop app windows-x64","conclusion":"success","steps":[{"conclusion":"success"}],"runner_id":1,"runner_name":"runner"}
]}
JSON

run_case() {
  local output="$TMP/output.txt"
  rm -f "$output" "$TMP/stdout" "$TMP/stderr"
  set +e
  (
    cd "$ROOT"
    PATH="$TMP/bin:$PATH" \
    GH_PRINT_RUN_URL="${GH_PRINT_RUN_URL:-}" \
    RUNS_FIXTURE="$RUNS_FIXTURE" \
    JOBS_FIXTURE="$JOBS_FIXTURE" \
    GITHUB_REF_NAME="${GITHUB_REF_NAME:-main}" \
    GITHUB_SHA=0123456789abcdef \
    GITHUB_REPOSITORY=owner/repo \
    GITHUB_RUN_ID=456 \
    GITHUB_OUTPUT="$output" \
    VERSION=1.2.3 \
    bash scripts/platform-release-build.sh
  ) >"$TMP/stdout" 2>"$TMP/stderr"
  local status=$?
  set -e
  printf '%s\n' "$status"
}

GH_PRINT_RUN_URL=1
RUNS_FIXTURE="$TMP/empty-runs.json"
JOBS_FIXTURE="$TMP/missing.json"
status=$(run_case)
[ "$status" = 0 ] || {
  echo "url-from-dispatch case exited $status" >&2
  cat "$TMP/stderr" >&2
  exit 1
}
grep -q '^run_id=123$' "$TMP/output.txt"
grep -q '^mobile_missing=\["ios"\]$' "$TMP/output.txt"
grep -q '^desktop_missing=\["macos-arm64"\]$' "$TMP/output.txt"
grep -q 'runner unavailable' "$TMP/stdout"
grep -q 'https://github.com/owner/repo/actions/runs/123' "$TMP/stdout"

echo "ok dispatched run URL is used even when the listing is empty"

unset GH_PRINT_RUN_URL
GITHUB_REF_NAME=v1.2.3
RUNS_FIXTURE="$TMP/tag-runs.json"
JOBS_FIXTURE="$TMP/missing.json"
status=$(run_case)
[ "$status" = 0 ] || {
  echo "tag-name-fallback case exited $status" >&2
  cat "$TMP/stderr" >&2
  exit 1
}
grep -q '^run_id=123$' "$TMP/output.txt"
grep -q 'runner unavailable' "$TMP/stdout"

echo "ok tag dispatch is found by run name when display_title is the commit"

GITHUB_REF_NAME=main
GH_PRINT_RUN_URL=1
RUNS_FIXTURE="$TMP/empty-runs.json"
JOBS_FIXTURE="$TMP/failed.json"
status=$(run_case)
[ "$status" = 1 ] || {
  echo "started-failure case exited $status" >&2
  cat "$TMP/stderr" >&2
  exit 1
}
grep -q 'Build ios finished as failure' "$TMP/stderr"

echo "ok started platform failures block the release"
