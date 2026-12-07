#!/usr/bin/env python3
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
workflow = (ROOT / ".github" / "workflows" / "build.yml").read_text(encoding="utf-8")

lines = workflow.splitlines(keepends=True)
try:
    start = lines.index("  cancel-on-verify-failure:\n")
except ValueError:
    raise SystemExit("cancel-on-verify-failure job is missing")
end = len(lines)
for index in range(start + 1, len(lines)):
    line = lines[index]
    if line.startswith("  ") and not line.startswith("   ") and line.strip().endswith(":"):
        end = index
        break
block = "".join(lines[start:end])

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
