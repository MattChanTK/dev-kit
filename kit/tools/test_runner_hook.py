"""Tests for tools/runner_hook.py (no runner, no network). Prints failures and one summary line."""
import contextlib
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import lane  # noqa: E402
import runner_hook as rh  # noqa: E402

failures, count = 0, 0


def test(name, check):
    global failures, count
    count += 1
    try:
        if check() is not True:
            failures += 1
            print(f"FAIL {name}")
    except Exception as error:
        failures += 1
        print(f"FAIL {name}: {error!r}")


tmp = tempfile.mkdtemp(prefix="runner-hook-test-")
LANES = os.path.join(tmp, "lanes")
ENV = {"KIT_LANE_DIR": LANES, "RUNNER_NAME": "mac-host one", "GITHUB_ACTIONS": "true", "GITHUB_REPOSITORY": "o/app",
       "GITHUB_REF": "refs/pull/7/merge", "GITHUB_WORKFLOW": "tests", "GITHUB_JOB": "tests", "GITHUB_RUN_ID": "42",
       "GITHUB_SERVER_URL": "https://github.com"}
JOB = os.path.join(LANES, "jobs", "mac-host_one.json")


def same_as_lane():
    rec, by = rh.job_record(ENV), lane.started_by(ENV)
    return rec["by"] == by["by"] and rec["by_url"] == by["by_url"] == "https://github.com/o/app/actions/runs/42"
test("by text and run link match lane.py (dashboard pairs them)", same_as_lane)
test("branch push names the branch", lambda: rh.job_record(dict(ENV, GITHUB_REF="refs/heads/main", GITHUB_REF_NAME="main"))["where"] == "main")
test("runner name is a safe file name", lambda: rh.runner_key({"RUNNER_NAME": "../x y"}) == ".._x_y" and rh.runner_key({}) == "runner")


def lifecycle():
    if rh.main(["started"], ENV) != 0 or not os.path.exists(JOB):
        return False
    rec = json.load(open(JOB))
    ok = rec["repo"] == "o/app" and rec["where"] == "PR #7" and rec["started_at"] > 0 and "worker_pid" in rec
    return ok and rh.main(["completed"], ENV) == 0 and not os.path.exists(JOB) and rh.main(["completed"], ENV) == 0
test("started writes the record, completed removes it (twice is fine)", lifecycle)


def never_fails():
    blocker = os.path.join(tmp, "file")
    open(blocker, "w").close()
    bad = dict(ENV, KIT_LANE_DIR=os.path.join(blocker, "lanes"))
    with contextlib.redirect_stderr(io.StringIO()):
        return rh.main(["started"], bad) == 0 and rh.main(["completed"], bad) == 0 and rh.main(["bogus"], bad) == 0
test("errors and bad args exit 0 (never fail a job)", never_fails)


def worker_walk():
    tree = {100: (90, "bash"), 90: (80, "/Users/x/actions-runners/app/bin/Runner.Worker"), 80: (1, "Runner.Listener")}
    parent = lambda pid: tree.get(pid, (None, ""))
    return rh.worker_pid(100, parent) == 90 and rh.worker_pid(80, parent) is None
test("worker pid is the nearest Runner.Worker ancestor", worker_walk)
test("worker pid outside a runner is None",
     lambda: rh.worker_pid(100, lambda pid: {100: (90, "python3"), 90: (1, "zsh")}.get(pid, (None, ""))) is None)
test("worker pid of this process is None or alive", lambda: rh.worker_pid() is None or rh.worker_pid() > 1)


def cli():
    env = dict(ENV, PATH=os.environ.get("PATH", "/usr/bin:/bin"))
    a = subprocess.run([sys.executable, "-I", os.path.join(HERE, "runner_hook.py"), "started"], env=env, timeout=10)
    made = os.path.exists(JOB)
    b = subprocess.run([sys.executable, "-I", os.path.join(HERE, "runner_hook.py"), "completed"], env=env, timeout=10)
    return a.returncode == 0 and made and b.returncode == 0 and not os.path.exists(JOB)
test("command line started / completed", cli)

shutil.rmtree(tmp, ignore_errors=True)
if failures:
    print(f"FAIL {failures} of {count} runner hook checks")
    sys.exit(1)
print(f"PASS {count} runner hook checks")
