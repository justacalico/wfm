#!/usr/bin/env python3
import json
import os
import sys


def never_started(job):
    return (
        not job.get("steps")
        and job.get("runner_id") in (None, 0)
        and not job.get("runner_name")
    )


def runner_missing(job):
    return job.get("conclusion") in {"failure", "cancelled", "timed_out"} and never_started(job)


def outcome(job):
    steps = job.get("steps") or []
    return f"{job.get('name')} finished as {job.get('conclusion')} with {len(steps)} recorded steps"


def main():
    if len(sys.argv) != 2:
        print("usage: check-release-jobs.py JOBS_JSON", file=sys.stderr)
        return 2

    with open(sys.argv[1], encoding="utf-8") as f:
        jobs = json.load(f).get("jobs", [])

    errors = []
    missing_mobile = []
    missing_desktop = []
    present_mobile = []
    present_desktop = []

    mobile_jobs = [j for j in jobs if str(j.get("name", "")).startswith("Build ")]
    desktop_jobs = [j for j in jobs if str(j.get("name", "")).startswith("Desktop app ")]
    if not mobile_jobs:
        errors.append("expected at least one mobile build job, found 0")
    if not desktop_jobs:
        errors.append("expected at least one Desktop app job, found 0")

    for job in mobile_jobs:
        name = str(job.get("name", "")).removeprefix("Build ")
        if job.get("conclusion") == "success":
            present_mobile.append(name)
        elif runner_missing(job):
            missing_mobile.append(name)
        else:
            errors.append(outcome(job))

    for job in desktop_jobs:
        name = str(job.get("name", "")).removeprefix("Desktop app ")
        if job.get("conclusion") == "success":
            present_desktop.append(name)
        elif runner_missing(job):
            missing_desktop.append(name)
        else:
            errors.append(outcome(job))

    if errors:
        for error in errors:
            print(error, file=sys.stderr)
        return 1

    values = {
        "mobile_missing": sorted(set(missing_mobile)),
        "desktop_missing": sorted(set(missing_desktop)),
        "mobile_present": sorted(set(present_mobile)),
        "desktop_present": sorted(set(present_desktop)),
    }
    output = os.environ.get("GITHUB_OUTPUT")
    if output:
        with open(output, "a", encoding="utf-8") as f:
            for key, value in values.items():
                f.write(f"{key}={json.dumps(value, separators=(',', ':'))}\n")
    if missing_mobile or missing_desktop:
        print(
            "runner unavailable; omitting "
            f"mobile={json.dumps(values['mobile_missing'], separators=(',', ':'))} "
            f"desktop={json.dumps(values['desktop_missing'], separators=(',', ':'))}"
        )
    else:
        print("all platform jobs ran successfully")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
