#!/usr/bin/env python3
"""Self-hosted runner job hook: tells kit/tools/qa_dashboard.py which job is running.

    runner_hook.py started      # run by the runner at job start (ACTIONS_RUNNER_HOOK_JOB_STARTED)
    runner_hook.py completed    # run at job end (ACTIONS_RUNNER_HOOK_JOB_COMPLETED)

Start writes <lane dir>/jobs/<runner name>.json (repo, PR or branch, workflow / job, run link, start
time, Runner.Worker pid). End removes it. One file per runner, since a runner runs one job at a time:
a missed end is replaced by the next start, and the dashboard drops a record whose worker is gone.
Lane dir: KIT_LANE_DIR, else ${TMPDIR}/kit-lanes (same as lane.py).

Never fails the job: every error is swallowed and the exit code is 0. Installed (copied next to the
runner, with wrapper scripts) by kit/tools/mac_runner.sh register / hooks. Standard library only.
"""
import json
import os
import re
import subprocess
import sys
import time

WALK_UP = 8


def lane_dir(env):
    path = env.get("KIT_LANE_DIR")
    if path:
        return path
    return os.path.join(env.get("TMPDIR") or "/tmp", "kit-lanes")


def runner_key(env):
    name = env.get("RUNNER_NAME") or "runner"
    return re.sub(r"[^A-Za-z0-9._-]", "_", name)[:100] or "runner"


def job_record(env, now=None):
    """Same 'by' text and run link as lane.py's started_by, so the dashboard can match a lane holder."""
    repo = env.get("GITHUB_REPOSITORY", "")
    ref = env.get("GITHUB_REF", "")
    pr = re.match(r"refs/pull/(\d+)/", ref)
    where = "PR #" + pr.group(1) if pr else (env.get("GITHUB_REF_NAME") or ref or "?")
    url = None
    if repo and env.get("GITHUB_RUN_ID"):
        url = "%s/%s/actions/runs/%s" % (env.get("GITHUB_SERVER_URL", "https://github.com"), repo, env["GITHUB_RUN_ID"])
    by = "GitHub %s %s · %s / %s" % (repo.split("/")[-1], where, env.get("GITHUB_WORKFLOW", "?"), env.get("GITHUB_JOB", "?"))
    return {"runner": env.get("RUNNER_NAME") or None, "repo": repo or None, "where": where,
            "workflow": env.get("GITHUB_WORKFLOW") or None, "job": env.get("GITHUB_JOB") or None,
            "by": by, "by_url": url, "started_at": now or time.time()}


def parent_of(pid):
    """(ppid, command) of pid via ps (macOS and Linux), or (None, '')."""
    try:
        out = subprocess.run(["ps", "-o", "ppid=,comm=", "-p", str(pid)], capture_output=True, text=True,
                             timeout=2).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return None, ""
    parts = out.split(None, 1)
    if not parts or not parts[0].isdigit():
        return None, ""
    return int(parts[0]), parts[1] if len(parts) > 1 else ""


def worker_pid(start=None, parent=parent_of):
    """Nearest ancestor whose command is Runner.Worker (the process that runs the job), or None."""
    pid = start or os.getpid()
    for _ in range(WALK_UP):
        ppid, _cmd = parent(pid)
        if not ppid or ppid <= 1:
            return None
        _pp, cmd = parent(ppid)
        if "Runner.Worker" in cmd:
            return ppid
        pid = ppid
    return None


def started(env, worker=None):
    d = os.path.join(lane_dir(env), "jobs")
    os.makedirs(d, exist_ok=True)
    rec = job_record(env)
    rec["worker_pid"] = worker
    key = runner_key(env)
    path, tmp = os.path.join(d, key + ".json"), os.path.join(d, ".%s.tmp" % key)
    with open(tmp, "w") as fh:
        json.dump(rec, fh)
    os.replace(tmp, path)


def completed(env):
    try:
        os.unlink(os.path.join(lane_dir(env), "jobs", runner_key(env) + ".json"))
    except FileNotFoundError:
        pass


def main(argv, env=None):
    env = os.environ if env is None else env
    try:
        if argv[:1] == ["started"]:
            started(env, worker_pid())
        elif argv[:1] == ["completed"]:
            completed(env)
        else:
            print("usage: runner_hook.py started|completed", file=sys.stderr)
    except Exception as exc:   # never fail the job
        print("runner_hook.py: %s (ignored)" % exc.__class__.__name__, file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
