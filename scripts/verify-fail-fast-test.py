#!/usr/bin/env python3
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
workflow = (ROOT / ".github" / "workflows" / "build.yml").read_text(encoding="utf-8")

start = workflow.find("\n  cancel-on-verify-failure:\n")
if start < 0:
    raise SystemExit("cancel-on-verify-failure job is missing")
start += 1
end = workflow.find("\n  filmcraft:\n", start)
if end < 0:
    raise SystemExit("cancel-on-verify-failure must be a top-level job before filmcraft")
block = workflow[start:end]

required = [
    "    name: Cancel remaining jobs on verify failure\n",
    "    needs: [verify]\n",
    "    if: ${{ always() && needs.verify.result == 'failure' }}\n",
    "    permissions:\n      actions: write\n",
    "    timeout-minutes: 2\n",
    '        run: gh run cancel "$GITHUB_RUN_ID" --repo "$GITHUB_REPOSITORY"\n',
]
missing = [line.strip() for line in required if line not in block]
if missing:
    print("cancel-on-verify-failure is misconfigured:")
    print("\n".join(missing))
    raise SystemExit(1)

print("ok verify failure cancels the workflow run")
