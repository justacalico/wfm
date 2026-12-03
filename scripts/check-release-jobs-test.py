#!/usr/bin/env python3
import importlib.util
import io
import json
import os
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("check_release_jobs", ROOT / "scripts" / "check-release-jobs.py")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


def job(name, conclusion="success", steps=None, runner_id=1, runner_name="runner"):
    if steps is None:
        steps = [{"conclusion": "success"}]
    return {
        "name": name,
        "conclusion": conclusion,
        "steps": steps,
        "runner_id": runner_id,
        "runner_name": runner_name,
    }


def fixture(**overrides):
    jobs = [
        job("Build android"),
        job("Build ios"),
        job("Desktop app linux-x86_64"),
        job("Desktop app linux-aarch64"),
        job("Desktop app macos-arm64"),
        job("Desktop app windows-x64"),
    ]
    return [overrides.get(j["name"], j) for j in jobs]


class ReleaseJobsTest(unittest.TestCase):
    def run_gate(self, jobs):
        with tempfile.TemporaryDirectory() as tmp:
            jobs_path = Path(tmp) / "jobs.json"
            output_path = Path(tmp) / "output.txt"
            jobs_path.write_text(json.dumps({"jobs": jobs}), encoding="utf-8")
            stdout = io.StringIO()
            stderr = io.StringIO()
            with patch.object(sys, "argv", ["check-release-jobs.py", str(jobs_path)]), patch.dict(os.environ, {"GITHUB_OUTPUT": str(output_path)}), redirect_stdout(stdout), redirect_stderr(stderr):
                code = module.main()
            values = {}
            if output_path.exists():
                for line in output_path.read_text(encoding="utf-8").splitlines():
                    key, value = line.split("=", 1)
                    values[key] = value
            return code, values, stdout.getvalue(), stderr.getvalue()

    def test_all_platform_jobs_success(self):
        code, values, stdout, _ = self.run_gate(fixture())
        self.assertEqual(code, 0)
        self.assertEqual(values["mobile_missing"], "[]")
        self.assertEqual(values["desktop_missing"], "[]")
        self.assertEqual(values["mobile_present"], '["android","ios"]')
        self.assertEqual(
            values["desktop_present"],
            '["linux-aarch64","linux-x86_64","macos-arm64","windows-x64"]',
        )
        self.assertIn("all platform jobs ran successfully", stdout)

    def test_runner_starved_mobile_and_desktop_are_omitted(self):
        jobs = fixture(
            **{
                "Build ios": job("Build ios", "cancelled", [], 0, ""),
                "Desktop app macos-arm64": job("Desktop app macos-arm64", "failure", [], 0, ""),
            }
        )
        code, values, stdout, _ = self.run_gate(jobs)
        self.assertEqual(code, 0)
        self.assertEqual(values["mobile_missing"], '["ios"]')
        self.assertEqual(values["desktop_missing"], '["macos-arm64"]')
        self.assertEqual(values["mobile_present"], '["android"]')
        self.assertIn("runner unavailable", stdout)

    def test_started_mobile_failure_blocks_release(self):
        jobs = fixture(
            **{
                "Build ios": job("Build ios", "failure", [{"conclusion": "failure"}], 1, "runner"),
            }
        )
        code, _, _, stderr = self.run_gate(jobs)
        self.assertEqual(code, 1)
        self.assertIn("Build ios finished as failure", stderr)

    def test_started_desktop_failure_blocks_release(self):
        jobs = fixture(
            **{
                "Desktop app macos-arm64": job("Desktop app macos-arm64", "failure", [{"conclusion": "failure"}], 1, "runner"),
            }
        )
        code, _, _, stderr = self.run_gate(jobs)
        self.assertEqual(code, 1)
        self.assertIn("Desktop app macos-arm64 finished as failure", stderr)

    def test_missing_platform_jobs_block_release(self):
        code, _, _, stderr = self.run_gate([job("Build android")])
        self.assertEqual(code, 1)
        self.assertIn("expected at least one Desktop app job", stderr)


if __name__ == "__main__":
    unittest.main()
