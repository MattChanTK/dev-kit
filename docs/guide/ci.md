# CI

## Workflows a project gets
| Template | Check name | Runs |
|---|---|---|
| `templates/core/.github/workflows/tests.yml` | `tests` | secret scan + `check.sh` (all suites, or `suites.conf` suites), in a light lane |
| 📱 `templates/ios/.github/workflows/swift.yml` | `swift ready` | Swift tests, unsigned Debug (and by dispatch Release and layouts) on a Mac |
| `templates/ops/.github/workflows/daily-data.yml` | (opt-in) | keyed data for a daily bot, see [Daily bot](daily-bot.md) |

Make `tests` (and `swift ready` for iOS) required on main: `kit/tools/protect_main.sh --apply`.

## Path suites (optional)
`lane.sh` is the run queue (heavy / light / quick), not this. Path suites pick which test commands run for a diff.

No `suites.conf` at the repo root: `check.sh` runs every `KIT_CHECKS` line, as before. Add `suites.conf` to opt in (starter: `templates/core/suites.conf.example`). `kit.sh update` replaces `kit/`, so the file stays next to `kit.env`, not inside `kit/`.

```
suite smoke npm test --silent
suite server npm test
suite web npm --prefix web test

always smoke
owns server server
owns web web
uses web server/mock_ws_harness.js
ignore docs
ignore README.md
```

Folder ownership, no patterns and no special names:
- `suite <name> <command>`: the command runs from the repo root.
- `owns <suite> <path>`: the suite owns that folder or file and everything under it. Each changed file goes to the most specific `owns` or `ignore` path that covers it, so `owns api server/api` beats `owns server server` for `server/api/x.js`. A path has one owner.
- `uses <suite> <path>`: the suite also runs when that path changes (a shared fixture). It adds to the owner and does not own the path.
- `ignore <path>`: changes there add no suite, except an explicit `uses` line for that file or a folder inside it (`ignore docs` plus `uses web docs/api.md` runs `web` for that file).
- `always <suite>`: runs on every plan.

A changed file that nothing owns or ignores runs every suite, so a new top-level folder is tested until someone gives it an owner. `kit/tools/ci_suites.sh why <file>…` prints which suites each file adds and the line that decides it.

A push to main (`KIT_MAIN_BRANCH` if that is set), a `v*` tag, or a manual `workflow_dispatch` run runs every suite. A pull request diffs the PR base (`CI_SUITES_BASE`). Local `check.sh` diffs the merge-base with `origin/main` (`KIT_MAIN_BRANCH`) against the working tree, plus untracked files. No `origin` ref runs every suite. A rename counts both paths. A missing PR base runs every suite. `qa.sh batch` and `qa.sh release` run every suite.

Copy the `CI_SUITES_*` env from the tests template into an existing `.github/workflows/tests.yml`, or the PR diff has no base sha and every suite runs.

Old forms still work until v1.8.0, with a warning: `path <glob> <suite|ignore>` lines (first match wins, and a suite named `smoke` always runs), and the v1.4.0 names (`lanes.conf`, `lane` lines, `ci_lanes.sh`, `CI_LANES_*`, `KIT_LANES_FILE`; a new name wins when both are set). One file can't mix `path` lines with `owns`/`uses`/`always`/`ignore`.

## Where jobs run
By default all CI runs on GitHub-hosted Linux (`ubuntu-latest`). A project can opt in to its own Mac 🍎 as a self-hosted runner. The choice is made per job by one expression in the workflow:

```mermaid
flowchart TB
    ev["PR or push"] --> p{"repo private?"}
    p -->|"no (public)"| gh["GitHub-hosted<br/>ubuntu-latest"]
    p -->|"yes"| v{"Actions variable<br/>KIT_MAC_RUNNER set?"}
    v -->|"no"| gh
    v -->|"yes"| l{"PR has label<br/>ci-on-github?"}
    l -->|"yes"| gh
    l -->|"no"| f{"PR from a fork?"}
    f -->|"yes"| gh
    f -->|"no"| t{"secret<br/>KIT_RUNNER_STATUS_TOKEN set?"}
    t -->|"no"| gh
    t -->|"yes"| on{"Mac runner online?"}
    on -->|"yes"| mac["self-hosted Mac 🍎<br/>every step in a lane"]
    on -->|"no, or API error"| gh
```

The `where` job (`kit/tools/ci_runner.sh pick`, GitHub-hosted, a few seconds) makes this choice and `tests` runs where it says. It is skipped, so it costs nothing, unless the repo is private and `KIT_MAC_RUNNER` is set. When it runs it bills one GitHub minute, so a run on the Mac costs 1 minute instead of the whole job. If the Mac was online at the pick but sleeps before `tests` starts, the job waits for it: add the `ci-on-github` label to the PR (that re-runs it on GitHub-hosted), or re-run once the Mac is awake.

## Self-hosted Mac runner (optional, 🍎, private repos only)
`kit/ops/setup_mac_runner.sh` installs a GitHub Actions runner as a launchd service in `~/actions-runners/<repo>` and sets the repo's `KIT_MAC_RUNNER` variable.

```bash
kit/ops/setup_mac_runner.sh register owner/repo [label]   # install runner + set variable (refuses public repos)
kit/ops/setup_mac_runner.sh enable owner/repo [label]     # runner already there: set variable only
kit/ops/setup_mac_runner.sh audit                         # list runners, flag any on a non-private repo
kit/ops/setup_mac_runner.sh remove owner/repo             # stop, unregister, clear variable
kit/ops/setup_mac_runner.sh register owner/repo [label] --user ci-runner   # run it as a separate Standard user (recommended)
kit/ops/setup_mac_runner.sh remove owner/repo --user ci-runner
```

**Separate runner user (recommended when the Mac holds keys).** CI runs whatever code a branch holds. Run as your own user, a job could read your `.env` files, keychain items your apps expose, or signal your dev processes. With `--user NAME` the runner runs as that user instead: a LaunchDaemon (starts at boot, no login needed) with `Nice 10`, `ProcessType Background` and low-priority disk IO, in `/Users/NAME/actions-runners/<repo>`, and a job-completed hook wipes `_work` after every job (the `_tool` cache stays). It refuses an admin user, root, or yourself, and needs sudo. It never changes your files: if your home is readable by other users (macOS default 755) it prints `chmod 700 ~` for you to run. A different user cannot signal your processes. `remove --user` unloads the daemon and unregisters; delete the user yourself afterwards. Limits: the daemon starts at boot with no login, so CI runs whenever the Mac is awake. The separate user protects your files, not one job from the next: a job can leave things in the runner user's home (files, a crontab, even an edited wipe hook). The registration and remove tokens (one repo, valid 1 hour) are passed to `config.sh` as arguments, so other local users could see them in `ps` for about a second.

**One queue and dashboard for every user.** `register --user` (or `share-lanes owner/repo --user NAME` for a runner made with v1.7.0) makes `/Users/Shared/kit-lanes` and `/Users/Shared/kit-qa-logs` (root, sticky 1777, like /tmp) and points the runner's logs at `/Users/Shared/kit-qa-logs/NAME`. When `/Users/Shared/kit-lanes` exists and `KIT_LANE_DIR` is unset, `lane.sh` and the QA dashboard use it, so CI and your local runs share slots and the dashboard shows every user's runs (with the user name) and opens their logs; finished runs stay in the Logs list as `<user>/<file>` (v1.7.3). Reinstall the dashboard agent once after upgrading (`python3 kit/ops/qa_dashboard.py --install-launchagent`): older agents pinned the old folder. Safety: each user writes status files only in its own `u-<uid>` folder; lock files are opened read-only without following links; other users' status files and logs are read only when owned by that user, size- and type-checked, and shown as text. The runner user can see the command, branch and folder name of your queued runs (commands are scrubbed of secrets and capped), and could hold a slot to block your runs: the dashboard flags runs longer than `KIT_LANE_LONG_S` (default 1 h), and `KIT_LANE_DIR=…` gives you a private queue again. The shared queue is fair play, not a security boundary: whoever made a lock file can delete and recreate it in the sticky folder. The boundary is the separate user and your `chmod 700 ~`.

Make the user first: System Settings > Users & Groups > Add User, type **Standard**, name `ci-runner` (or `sudo sysadminctl -addUser ci-runner -password -`). Never install a runner on a machine that serves production.
Set the variable before the PR that adds the workflow merges, or CI goes to GitHub-hosted.

Set up (on the Mac, in the repo's checkout):
1. `kit/tools/kit.sh update <latest tag>`.
2. Runner:
   - No runner yet: `kit/ops/setup_mac_runner.sh register owner/repo [label]` (label defaults to `mac`). Refuses a repo that is not private; installs the runner as a launchd service in `~/actions-runners/<repo>`; sets `KIT_MAC_RUNNER`.
   - Runner already in `~/actions-runners/<repo>`: `kit/ops/setup_mac_runner.sh enable owner/repo [label]` (sets the variable only).
   - Runner somewhere else (set up by hand): `gh variable set KIT_MAC_RUNNER --repo owner/repo --body <label>`. Its label is in the repo's Settings > Actions > Runners. `audit` won't see it; to fix, remove it on GitHub and `register` again.
3. Set the variable before step 4 merges, or CI goes to GitHub-hosted.
   Required for the Mac to be used (since v1.7.1; without it CI stays on GitHub-hosted, with a warning), and so CI falls back to GitHub-hosted while the Mac is off or asleep: make a fine-grained token (github.com > Settings > Developer settings > Fine-grained tokens) for **this repo only**, permission **Administration: Read-only**, nothing else, and save it as the repo Actions secret `KIT_RUNNER_STATUS_TOKEN` (`gh secret set KIT_RUNNER_STATUS_TOKEN --repo owner/repo`, paste at the prompt). `ci_runner.sh` never prints it. If it leaks, it reads this repo's settings: runners, deploy keys, webhooks, collaborators, branch rules; it cannot read code, secret values, or change anything. Revoke it on the same page. The `where` job runs `kit/tools/ci_runner.sh` from the PR branch with the token in its env, so anyone who can push a branch to the repo can read it: fine for a one-owner repo; with collaborators, treat it as shared with them (fork PRs never get it).
4. Copy `templates/core/.github/workflows/tests.yml` (runs `check.sh` in a light lane, so it queues with local runs and shows on the QA dashboard) (and `templates/ios/.github/workflows/swift.yml` for iOS) into `.github/workflows/`, keeping your env values. `kit/tools/check.sh`, commit, PR. That PR's CI should run on the Mac.

Turn off: `kit/ops/setup_mac_runner.sh remove owner/repo`, or delete the variable in Settings > Secrets and variables > Actions (runner stays, CI goes to GitHub-hosted). If the machine is asleep, jobs wait for it.

**Never put a self-hosted runner on a public repo.** A pull request from a fork can change the workflow and run any code on that machine. Guards: `register` refuses non-private repos, `audit` flags them, `push.sh` refuses to push from such a checkout. Before making a repo public, run `setup_mac_runner.sh remove`.

Because CI on the Mac shares the machine with local work, every step of a self-hosted job goes through `lane.sh` (enforced by `lint_repo.py workflows`): `tests` in light, gates in quick, builds in heavy. So CI jobs queue with local runs and show on the dashboard.

Workflows never run `git config --global`: on a self-hosted machine that would change the owner's git identity. They set `GIT_AUTHOR_*` / `GIT_COMMITTER_*` env instead.

## 📱 The Swift merge gate
GitHub macOS minutes are costly and Macs sleep, so Swift checks don't run on every push. A few-second gate (`kit/ios/swift_gate.sh`, quick lane) decides, and `swift ready` is the one required check.

```mermaid
flowchart TB
    pr["PR event"] --> ch{"app files changed?<br/>(KIT_APP_FILE_RE)"}
    ch -->|"no"| none["none: swift ready passes"]
    ch -->|"yes"| sk{"skip-swift label?<br/>(owner only)"}
    sk -->|"yes"| ov["override: passes"]
    sk -->|"no"| note{"mac-pass git note<br/>for this tree?"}
    note -->|"yes"| skip["skip: passes"]
    note -->|"no"| lab{"run-swift-checks label<br/>just added?"}
    lab -->|"no"| wait["wait: swift ready red<br/>(merge blocked)"]
    lab -->|"yes"| run["run: Swift tests + unsigned Debug<br/>on Mac (heavy lane)"]
    run -->|"pass"| ok["swift ready green<br/>+ note written for tree"]
```

Two ways to get a pass:
1. On a clean Mac checkout of the PR head, run `kit/ios/mac_pass.sh`. It runs `KIT_TEST_CMD` and an unsigned Debug build, then pushes a git note (`refs/notes/mac-pass`) for that tree. A project with its own pass stamps can skip work already done on that tree: `KIT_MAC_PASS_REUSE_TESTS`, `KIT_MAC_PASS_REUSE_DEBUG` and `KIT_MAC_PASS_AFTER_DEBUG` in kit.env. Then add the `run-swift-checks` label: the gate sees the note and skips the Mac job.
2. Add `run-swift-checks` without a note: the Mac job runs once.

A later push needs the label re-added or a new mac pass. Add the label once, after the push, as its own step (pushing and labelling at the same moment can leave a cancelled run). `ci-on-github` runs on GitHub-hosted, where Swift tests are skipped, so it never counts as a Swift pass.

Release builds 📱: `kit/ios/build.sh Debug` and `Release` stamp the SHA they built; `release_check.sh same-sha` checks both match before an upload. `kit/ios/testflight.sh` uploads with the next build number from App Store Connect.

---
[Guide index](README.md)
