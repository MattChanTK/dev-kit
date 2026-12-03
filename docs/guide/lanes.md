# Lanes: sharing one machine

Parallel sessions, CI jobs on a self-hosted runner, and QA runs can all land on one machine. Without a queue, two Xcode builds and a test run at once can swap the machine to a crawl. `kit/tools/lane.sh` is that queue. Which test commands a diff runs is separate: optional `suites.conf`, in [CI](ci.md#path-suites-optional).

```bash
kit/tools/lane.sh heavy -- kit/ios/build.sh Release   # builds, simulators, layout checks
kit/tools/lane.sh light -- kit/tools/check.sh         # tests, linters
kit/tools/lane.sh quick -- some-gate-script           # few-second jobs (CI gates)
```

| Lane | Slots (default) | For | Setting |
|---|---|---|---|
| heavy | 1 | builds, simulators, layout checks, anything that eats CPU or memory | fixed at 1 |
| light | 3 | test suites, linters, the CI `tests` job | `KIT_LANE_LIGHT_SLOTS` |
| quick ⚡ | 10, each capped at 30 s | CI gates, status checks | `KIT_LANE_QUICK_SLOTS`, `KIT_LANE_QUICK_MAX_S` |

How it works:
- A slot is a kernel file lock (`flock`) on a file in `KIT_LANE_DIR` (default `$TMPDIR/kit-lanes`). The kernel frees it when the process exits, crashes or is killed. No pid files, nothing to clean up.
- Heavy and light are separate pools: one heavy run and three light runs can go at the same time.
- Quick has its own slots so a long light run never blocks a few-second gate. Quick runs show in the light lane on the dashboard. First come, first served among waiting quick runs. A quick run over the cap is stopped (its whole process group) and exits 124: move that job to the light lane.
- Nesting: a run inside a lane sets `KIT_LANE_RANK`. Kit scripts call `need_lane` (in `lib.sh`), which re-runs the script under `lane.sh` only if it doesn't already hold a slot of that rank or higher. So `qa.sh` holding heavy can call `build.sh` without deadlocking.
- Logs: each run's output still goes to your terminal and is also saved to `~/qa-logs/lane-<time>-<pid>-<command>.log` (last 50 kept) for the dashboard. The command sees pipes, not a terminal, so no colour.

```mermaid
flowchart TB
    subgraph callers["Callers"]
        s1["session A: check.sh"]
        s2["session B: build.sh"]
        s3["CI job on self-hosted runner"]
        s4["qa.sh batch"]
    end
    callers --> L{"lane.sh<br/>which lane?"}
    L -->|"heavy"| H["heavy slot x1"]
    L -->|"light"| Li["light slots x3"]
    L -->|"quick"| Q["quick slots x10<br/>30 s cap"]
    H & Li & Q --> run["run command<br/>tee output to ~/qa-logs/lane-*.log"]
    H & Li & Q -.->|"state files: meta/pid.json"| D["QA dashboard"]
    run -.-> D
```

Waiting runs print a notice every few seconds and are listed as waiters on the dashboard.

**Lane enforcement.** `python3 kit/tools/lint_repo.py workflows` fails if any `run:` step of a job that can run on the self-hosted runner is not wrapped in `lane.sh`. For iOS projects 📱, `lint_repo.py` also flags raw `xcodebuild`, `simctl` or `check_layouts.sh` calls outside the lane-guarded wrappers (`kit/ios/xcodebuild.sh`, `kit/ios/simctl.sh`).

---
[Guide index](README.md)
