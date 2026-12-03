# QA and the dashboard

## qa.sh
One entry point for every QA run. The commands come from `kit.env`, so the same tool serves any project.

| Mode | What it does |
|---|---|
| `qa.sh smoke` | quick check of the current tree (dirty OK): `KIT_QA_SMOKE` |
| `qa.sh pr N` | one PR's checks in a temp worktree; `KIT_QA_SELECT` can pick commands from the changed paths |
| `qa.sh batch N M ...` | each PR's full checks, then stack them off main (stops on conflicts), builds if app files changed, one layout check if UI changed 📱, then `KIT_QA_AFTER_PASS` per PR head |
| `qa.sh release NAME` | on a clean tree only: each `KIT_QA_RELEASE_<NAME>` step in order, stopping at the first failure; prints GO or NO-GO |
| `--print-plan` | show the steps, run nothing |

`qa.sh` never merges, pushes to main, uploads or calls paid APIs. Every run is queued through `lane.sh` and logs to `KIT_QA_LOG_DIR` (default `~/qa-logs`).

```mermaid
flowchart LR
    q["qa.sh batch 12 14"] --> w["temp worktree per PR"]
    w --> sel{"KIT_QA_SELECT<br/>changed paths"}
    sel --> full["KIT_QA_FULL / selected commands<br/>(light lane)"]
    full --> stack["stack PRs off main"]
    stack --> app{"app changed?"}
    app -->|"yes"| b["KIT_QA_BUILDS<br/>(heavy lane)"]
    app -->|"no"| ui
    b --> ui{"UI changed? 📱"}
    ui -->|"yes"| lay["KIT_QA_LAYOUT<br/>(heavy lane)"]
    ui -->|"no"| after
    lay --> after["KIT_QA_AFTER_PASS<br/>per PR head"]
    after --> res(["PASS / FAIL + logs"])
```

## QA dashboard
`kit/ops/qa_dashboard.py` serves a read-only status page on the local network (port 8765). It has no controls.

```mermaid
flowchart LR
    lanes["lane state<br/>KIT_LANE_DIR/meta/*.json"] --> dash["qa_dashboard.py<br/>(LAN page, port 8765)"]
    logs["~/qa-logs/*.log"] --> dash
    gh["gh: open PRs in your<br/>repos that use dev-kit"] --> dash
    host["load; 🍎 swap, booted simulators"] --> dash
    dash -->|"token in URL or cookie"| phone["browser on same Wi-Fi"]
```

What it shows: lane holders and waiters (who started each: GitHub job link, agent session or terminal; tap a row for its log), log tails, machine load, and open PRs. Open PRs come from every repo of yours pushed in the last 30 days that has `kit/VERSION`, or from `KIT_DASHBOARD_REPOS` if set.

- Access needs a private token, kept in `~/.config/kit-qa-dashboard/` (chmod 600). `kit/ops/dashboard_url.sh` gives the bookmark URL. Never paste or log the token.
- 🍎 `python3 kit/ops/qa_dashboard.py --install-launchagent` starts it at login.

## check.sh
`kit/tools/check.sh` is the one fast-test command: every command in the project's `KIT_CHECKS` (or, when `suites.conf` is present, the suites from `ci_suites.sh`), plus the kit's own self-tests (each in a clean env via `run_kit_test.sh`, so a project's `kit.env` can't break them) when `kit/` changed: a kit bump or kit edit on this branch, uncommitted kit files, or no `origin/<main>` to compare with. Each tag is already tested by dev-kit's CI on Linux and macOS, so an unchanged kit/ skips them (one `Kit: self-tests skip …` line). `KIT_SELFTEST=1` forces them, `KIT_SELFTEST=0` skips. One line per suite, failures in full, exit 1 if any failed. It runs freely, on Linux too, and is what CI's `tests` job runs.

---
[Guide index](README.md)
