# Changelog

## v1.7.3 (2026-12-06)
- Fix: the QA dashboard's Logs list now keeps finished CI runs. It listed only your own `KIT_QA_LOG_DIR`, so a CI runner user's log in `/Users/Shared/kit-qa-logs/<user>` could be opened only from its lane row while the run was live, and vanished from the page when the run ended. The list now merges every other user's logs as `<user>/<file>`, newest first, still capped at 40; the newest can be selected by default and is tailed and scrubbed as before.
- Same safety as live logs: new `lane_shared.list_user_logs()` lists a folder only when its name is a user that owns it, and a file only when it is a regular file (not a link) owned by that user, with a plain file name; your own shared folder is skipped (your logs come from `KIT_QA_LOG_DIR`).
- Tests: 3 more in `kit/tools/test_lane_shared.py`, 1 more in `kit/ops/test_qa_dashboard.py` (which now points `KIT_SHARED_LOG_DIR` at a temp folder, never the host's).
- Upgrade: `kit/tools/kit.sh update v1.7.3`, then restart the dashboard (`python3 kit/ops/qa_dashboard.py --install-launchagent`).

## v1.7.2 (2026-12-06)
- Fix: `kit/ops/test_setup_mac_runner.sh` no longer reads the host's `/Library/LaunchDaemons`. On a Mac with a runner user daemon (`register --user`), `audit: all private passes` and `audit: no runners passes` failed, so `check.sh` failed on that Mac's CI. The test's `run` now pins `KIT_DAEMONS_DIR` to an empty temp folder; new check plants a host daemon and confirms it is ignored. Test-only.
- Upgrade: `kit/tools/kit.sh update v1.7.2`.

## v1.7.1 (2026-12-06)
- **CI runner fail-safe.** `ci_runner.sh pick` with no `KIT_RUNNER_STATUS_TOKEN` now sends jobs to GitHub-hosted (with a warning) instead of the unchecked Mac, so a variable set before the runner or secret exists can't leave every run waiting.
- **One run queue and dashboard for every user of a Mac.** New `kit/tools/lane_shared.py`. When `/Users/Shared/kit-lanes` exists (real, sticky folder owned by root or you) and `KIT_LANE_DIR` is unset, `lane.sh` and `kit/ops/qa_dashboard.py` use it: CI on a separate runner user and your own runs share slots, and the dashboard lists every user's runs with the user name and opens their logs from `/Users/Shared/kit-qa-logs/<user>`.
- Hardened for a folder another user can write: lock files opened read-only with `O_NOFOLLOW` and `O_NONBLOCK` (planted links and FIFOs refused, nothing truncated); each user writes status only in its own `u-<uid>/meta`; other users' status files and logs are read only when owned by that user, not links, size-capped, with known keys and types; the user name comes from the owner, not the file. Status files record the command scrubbed of secrets (`scrub_report`) and capped at 300 characters. The dashboard flags runs over `KIT_LANE_LONG_S` (default 1 h) and still offers no actions.
- `setup_mac_runner.sh register --user` now also makes the shared folders and sets the runner's `KIT_QA_LOG_DIR`; new `share-lanes owner/repo --user NAME` does just that for a runner made with v1.7.0 (and restarts it).
- The dashboard LaunchAgent pins `KIT_LANE_DIR` only when you set it.
- Tests: `kit/tools/test_lane_shared.py` (27, planted links/FIFOs/foreign files, lane.py end to end), 7 more in `test_setup_mac_runner.sh`, `test_ci_runner.sh` updated.
- Upgrade: `kit/tools/kit.sh update v1.7.1`. Runner made with v1.7.0: `kit/ops/setup_mac_runner.sh share-lanes owner/repo --user NAME`, then reinstall the dashboard agent (`python3 kit/ops/qa_dashboard.py --install-launchagent`). Make sure the repo has the `KIT_RUNNER_STATUS_TOKEN` secret, or CI stays on GitHub-hosted.

## v1.7.0 (2026-12-05)
- **Mac when online, GitHub when not.** `templates/core/.github/workflows/tests.yml` has a new `where` job: new `kit/tools/ci_runner.sh pick` sends `tests` to the self-hosted runner (`KIT_MAC_RUNNER`) only when a runner with that label is online, and to GitHub-hosted when it is offline, the runner API fails, or anything is unclear. CI no longer waits for a sleeping Mac. The `tests` check name is unchanged.
- The online check reads the repo's runner list with a new optional repo secret `KIT_RUNNER_STATUS_TOKEN` (fine-grained, this repo only, Administration: read). Without it, behaviour is as in v1.6: the Mac, waiting while it sleeps (with a warning in the log). Never printed.
- Fork PRs now always run on GitHub-hosted (head repo must be the repo itself), on top of the private-repo and `ci-on-github` rules.
- `where` is skipped (no billed minute) unless the repo is private and `KIT_MAC_RUNNER` is set. When it runs it costs one GitHub minute per run, on the Mac path and on the fallback alike.
- `lint_repo.py workflows` counts a job whose `runs-on` uses `outputs.runs_on` as self-hosted, so its steps must go through `lane.sh`. Tests: `kit/tools/test_ci_runner.sh` (fake gh), new `test_lint_repo.py` case.
- The old suites forms (`path` globs, lane names, `ci_lanes.sh`) keep working one more release: removal moves to v1.8.0.
- **Separate runner user.** `kit/ops/setup_mac_runner.sh register owner/repo [label] --user NAME` (and `remove … --user NAME`) runs the runner as a separate Standard macOS user: LaunchDaemon with `UserName`, `Nice 10`, `ProcessType Background`, low-priority IO; runner in `/Users/NAME/actions-runners/<repo>`; a job-completed hook wipes `_work` after every job. Refuses admin, root and the current user. Never touches the owner's files; prints `chmod 700 ~` advice when home is readable by others. Registration token passed straight to `config.sh`, never written or printed. `audit` also lists these daemons. Tests: 24 new fake checks in `kit/ops/test_setup_mac_runner.sh`.
- `templates/ios/.github/workflows/swift.yml` is unchanged (its Mac job runs only on a label).
- Upgrade: `kit/tools/kit.sh update v1.7.0`. If you use `KIT_MAC_RUNNER`, copy the `where` job and the new `tests` `needs`/`if`/`runs-on` lines from the template, then add the secret ([guide: CI](docs/guide/ci.md)).

## v1.6.2 (2026-12-05)
- New optional working template `kit/roles/staff-engineer.md`: one lead agent session (Staff Engineer) the owner names, with written authority to approve plans, push and PR opening, and review code; feature sessions follow it. The owner keeps merges, paid actions, their accounts and keys, and production. Covers the delegation table, merge rule (green checks, zero open review threads, re-review after a late fix), integration branch and test page, handoff notes and start prompt, and lessons from a first release run this way. Docs only, no tool reads it.
- `templates/core/AGENTS.md`: short "Staff Engineer (optional)" section so any agent knows the term and offers it once on multi-session work. Off until the owner names a lead.
- Guide page `docs/guide/staff-engineer.md`.
- Upgrade: `kit/tools/kit.sh update v1.6.2`. Optional: copy the "Staff Engineer (optional)" section into your AGENTS.md (before `## QA`). `kit.sh update` does not touch AGENTS.md.

## v1.6.1 (2026-12-05)
- `kit/ios/select_xcode.sh`: reads `xcodebuild -version` whole before matching. The old `| head -1 | grep -q` pipe died of SIGPIPE under `pipefail` and failed the Swift workflow's first Mac step with the right Xcode active. New `kit/ios/test_select_xcode.sh` (fake late-writing xcodebuild).
- Upgrade: `kit/tools/kit.sh update v1.6.1`.

## v1.6.0 (2026-12-03)
- **Folder ownership for suites.** `suites.conf` now says which folders each suite owns instead of matching path patterns: `owns <suite> <path>`, `uses <suite> <path>` (shared fixture, adds without owning), `ignore <path>`, `always <suite>`. A path is a folder or file, no patterns. Each changed file goes to the most specific `owns`/`ignore` path; a file nothing covers runs every suite. No suite name is special: `smoke` runs every time only with `always smoke`.
- `kit/tools/ci_suites.sh why <file>…` prints which suites each file adds and the line that decides it.
- Bad paths fail closed: patterns, `..`, absolute paths, the repo root, or a path with two owners.
- Old forms keep working until v1.7.0 (was v1.6.0), with a warning: `path <glob>` lines with smoke-by-name, and the v1.4.0 lane names. One file can't mix `path` lines with the new lines.
- Upgrade: `kit/tools/kit.sh update v1.6.0`. Then turn each `path <dir>/* <suite>` into `owns <suite> <dir>`, `path <x> ignore` into `ignore <x>`, add `always smoke` if you had a smoke suite, and check with `kit/tools/ci_suites.sh why <file>`.

## v1.5.0 (2026-12-03)
- Path lanes are now **suites**, so "lane" means only the `lane.sh` run queue. `lanes.conf` → `suites.conf`, `ci_lanes.sh` → `ci_suites.sh`, `lane <name> <cmd>` → `suite <name> <cmd>`, `CI_LANES_*` → `CI_SUITES_*`, `KIT_LANES_FILE` → `KIT_SUITES_FILE`. `kit/tools/lane.sh` is unchanged.
- The v1.4.0 names still work until v1.6.0: `lanes.conf` is read (with a warning) when there is no `suites.conf`, `lane` lines parse, `CI_LANES_*` and `KIT_LANES_FILE` apply when the new name is unset, and `ci_lanes.sh` is a shim.
- `commit.sh` and `kit.sh contribute` add the trailer only when `KIT_ATTRIBUTION` has text; a blank value adds none (#43). `kit.env.example` documents it as opt-in.
- Upgrade: `kit/tools/kit.sh update v1.5.0`. Then rename `lanes.conf` to `suites.conf` and its `lane` lines to `suite`, and `CI_LANES_*` to `CI_SUITES_*` (and `ci_lanes.sh` to `ci_suites.sh`) in your workflows.

## v1.4.0 (2026-12-03)
- Optional repo-root `lanes.conf`: path globs pick which commands `check.sh` runs. No file: every `KIT_CHECKS` line, as before. `smoke` always runs. An unmatched path runs every lane. A push to main, a `v*` tag, or `workflow_dispatch` runs every lane. Local `check.sh` diffs against `origin/main` (the whole branch, plus uncommitted files); no origin ref runs every lane. A rename counts both paths. `qa.sh batch` and `qa.sh release` run every lane.
- Upgrade: `kit/tools/kit.sh update v1.4.0`. To opt in, add `lanes.conf` (see `templates/core/lanes.conf.example`) and copy the `CI_LANES_*` env from `templates/core/.github/workflows/tests.yml`.

## v1.3.1 (2026-12-02)
- `templates/core/AGENTS.md` (the rules file; `CLAUDE.md` is a symlink to it): feature and fix PRs add a test that fails if the change breaks. Strongly recommended, not a gate. Skip when overkill (tiny, docs, tooling, hard-to-test UI) and say why in the PR. `templates/core/docs/TESTING.md` points at that rule.
- No Co-authored-by trailer unless `KIT_ATTRIBUTION` is set (`kit/tools/test_commit.sh`).
- Upgrade: `kit/tools/kit.sh update v1.3.1`. Optional: copy the new line into your AGENTS.md. `kit.sh update` does not overwrite an existing one.

## v1.3.0 (2026-12-01)
- **Add-on settings files.** Core still reads `kit.env`. When an add-on is installed (`kit/ios/` exists), the tools also read its own optional `kit.ios.env` right after `kit.env` and before `.env.local`: `lib.sh` for the bash tools, `kit_env.py` for Python (one bash read of both files, then the process environment still wins). A key set in both files takes the `kit.ios.env` value, so an uncommented line there overrides `kit.env`. Nothing is read without the add-on. Same name for future add-ons: `kit.<addon>.env`.
- `install.sh --ios` copies `templates/ios/kit.ios.env` (commented iOS defaults) to the project root; it never overwrites an existing one. The iOS block moved out of `templates/core/kit.env.example`. `kit.sh update` does not touch project env files.
- Existing apps keep working: iOS keys already in `kit.env` (`KIT_XCODE_PROJECT`, `KIT_SCHEME`, `KIT_LAYOUT_*`, `KIT_MAC_PASS_*`, ...) are read as before. Move them to `kit.ios.env` when you like.
- TestFlight What to Test is each app's own text. `kit/ios/testflight_beta.py` refuses an external submit only when the build's en-US What to Test is missing or blank. Apple's 4000-character cap is unchanged. The getting-started footer still appends as before. `testflight_notes.py` and `testflight_beta.py` now load the project's settings files themselves.
- A recommended heading-plus-bullets template is in `templates/ios/AGENTS.ios.md`. Set `KIT_WHAT_TO_TEST_LINT=1` in `kit.ios.env` to enforce it (heading and bullets in the app's own notes, before the footer; no PR numbers, ticket ids, or SHA-like tokens). Optional `KIT_WHAT_TO_TEST_FORBID` is a comma list of extra forbidden words, used only when that lint is on.
- `python3 kit/ios/testflight_notes.py --lint <file>` prints the character count and the recommended-template result, with no network. It exits nonzero only when the lint is enabled.
- Upgrade: `kit/tools/kit.sh update v1.3.0`. For every iOS app, `kit/ios/testflight_beta.py` now refuses an external submit if the build's en-US What to Test is missing or blank; the order is upload → notes → beta (it exits before adding the build to any group). For the commented iOS defaults in an existing app, copy `templates/ios/kit.ios.env` from dev-kit to the project root once (never overwritten by the kit). Check that no uncommented line in a new `kit.ios.env` unintentionally overrides a `kit.env` value.

## v1.2.2 (2026-12-02)
- `kit/ios/test_check_layouts.sh` "per-phone hard limit": checks only its own fake hung phone (`sleep 61`, by pid). Before, it counted every `sleep 61` on the machine with `pgrep`, so two kit test runs at once on the dev Mac (two PRs' CI) failed each other.
- Upgrade: `kit/tools/kit.sh update v1.2.2`. Test-only; nothing to change.

## v1.2.1 (2026-12-01)
- `kit/ios/check_layouts.sh` makes `build/` before the simulator build: on a fresh clone the build log redirect failed and the run stopped with `LAYOUT BUILD FAILED` in 3 s.
- `kit/ios/check_layouts.sh` exit status: each phone writes its status to `build/layout-logs/<phone>.log.status`; the run fails when one is missing or non-zero. Before, it used `wait`, which on macOS bash 3.2 lost a long-finished phone's status and exited 1 with `LAYOUT 220 passed, 0 failed`. Old phone logs are cleared first, so the counts are this run's.
- Upgrade: `kit/tools/kit.sh update v1.2.1`.

## v1.2.0 (2026-12-01)
- `kit/ios/check_layouts.sh` session mode (`KIT_LAYOUT_SESSION=1`): one app launch per phone; the script waits for the app's ready file (`KIT_LAYOUT_READY_TIMEOUT`, 300 s; one relaunch, then `app never ready`), then sends each shot through `Documents/kit-layout-command.json` (`token`, `state`, `orientation`, `args`) and waits for the ack (`KIT_LAYOUT_STEP_TIMEOUT`, 20 s) and a settled dump (`layout_rules.py --probe`). Much faster than a launch per shot. Protocol in `templates/ios/LayoutDump.swift`'s header.
- Shot lines take an optional 4th column, the text sizes for that line (default `KIT_LAYOUT_TEXT_SIZES`); shots are grouped by size. `KIT_LAYOUT_LAUNCH_ARGS` (every launch), `KIT_LAYOUT_GRANT` (simctl privacy grants). Screenshots retry `--display=primary` (two-screen simulators).
- `kit/tools/layout_rules.py`: `required` entries can be a list (one of them); top-level `sets` with `extends`; `if_present` / `if_absent` rules per id; `equal_inset` `inset`/`inset_tol`/`optional`; `gap` `top_half_only`; a dump's `state` and `textSize` stamps must match `--state` / `--text-size`; `--probe` (fresh, stamped, container drawn, `settle_any`). New tests in `test_layout_rules.py` (33) and `test_check_layouts.sh` (22, session mode against a fake app).
- Upgrade: `kit/tools/kit.sh update v1.2.0`. Nothing to change: launch mode and existing rules work as before.

## v1.1.2 (2026-12-01)
- `kit/tools/qa.sh release NAME` (and the `qa.sh NAME` shortcut): refuses a dirty tree (uncommitted or untracked files) with NO-GO before taking a lane, and stops at the first failed step (the rest print `skip:`). Before, it ran every step, so a failed test still ran a long layout check. `--print-plan` says so. Tests in `kit/tools/test_qa.sh`.
- Upgrade: `kit/tools/kit.sh update v1.1.2`. Nothing else; order `KIT_QA_RELEASE_<NAME>` cheap steps first.

## v1.1.1 (2026-12-01)
- The check that dev-kit's workflow templates (`templates/*/.github/workflows/`) run every Mac step in a lane moved out of `kit/tools/test_lint_repo.py` into `tests/test_workflow_templates.py`, outside `kit/`, so it is never copied into projects. dev-kit's `test.yml` runs it. Before, it ran in any repo with a `templates/` folder and failed a project that keeps app content there.
- `kit/tools/check.sh` always runs `lint_repo.py workflows` (this repo's own Mac CI steps in a lane; nothing to check without `.github/workflows`). Before, a project ran it only if it added it to `KIT_CHECKS`.
- `kit/ios/mac_pass.sh`: optional reuse hooks in kit.env, so a project with its own pass stamps can drop its fork. `KIT_MAC_PASS_REUSE_TESTS` (exit 0: tests already passed on this tree; its one line is shown), `KIT_MAC_PASS_REUSE_DEBUG` (exit 0: Debug build already passed), `KIT_MAC_PASS_AFTER_DEBUG` (runs after a Debug build passes here). Unset = same as before. New test `kit/ios/test_mac_pass.sh` (in `check.sh`): dirty tree refused, note pushed, failing tests stop it, each hook.
- Upgrade: `kit/tools/kit.sh update v1.1.1`, `kit/tools/check.sh`: if it now fails `lint_repo`, wrap the named Mac CI steps in `kit/tools/lane.sh` (see v0.7.5). Optional: set the `KIT_MAC_PASS_*` hooks.

## v1.1.0 (2026-12-01)
- New **ops add-on** `kit/ops/` (one machine shared by sessions and CI), out of core: the QA dashboard (`qa_dashboard.py`, `dashboard_url.sh`) and the self-hosted runner tool, renamed `setup_mac_runner.sh` (register, enable, remove, audit), with their tests. `templates/daily/` is now `templates/ops/`. About 1,800 lines out of core.
- Core keeps lanes, the `lint_ops` lane check and the push guard: new `kit/tools/runner_guard.sh` (what `mac_runner.sh check-here` did; `push.sh` calls it; tested in core).
- `./install.sh <repo> --ops` adds it; `--ios` implies it. `kit.sh update` keeps `kit/ops/` where it is and adds it to kits from before v1.1.0 (dashboard in `kit/tools/`). `kit.sh update [tag] --no-ops` leaves it out (also on the same tag: removes it). Several projects on one machine need it in only one: the dashboard shows every kit repo. `status`/`contribute` treat a missing `kit/ops/` like a missing `kit/ios/`.
- Renamed: `kit/tools/lint_ops.py` → `kit/tools/lint_repo.py` ("ops" now names the add-on; the linter is core). `test_lint_ops.py` → `test_lint_repo.py`.
- Stubs at `kit/tools/qa_dashboard.py`, `dashboard_url.sh`, `mac_runner.sh` and `lint_ops.py` run the new ones (a LaunchAgent installed from the old path keeps working). They go in v1.2.0.
- Upgrade: `kit/tools/kit.sh update v1.1.0` (add `--no-ops` if this project doesn't run the dashboard or manage runners), `kit/tools/check.sh`. Replace `kit/tools/qa_dashboard.py`, `dashboard_url.sh` with `kit/ops/...`, `kit/tools/mac_runner.sh` with `kit/ops/setup_mac_runner.sh`, and `lint_ops.py` with `lint_repo.py` in your kit.env (`KIT_CHECKS`), AGENTS.md, docs and workflow comments. On the dashboard machine run `python3 kit/ops/qa_dashboard.py --install-launchagent` once.

## v1.0.1 (2026-12-01)
- `kit/tools/check.sh` runs the kit's self-tests only when `kit/` changed: a kit bump or kit edit on this branch (diff against the merge base with `origin/KIT_MAIN_BRANCH`), uncommitted or untracked kit files, or no base to compare with. Each tag is already tested by dev-kit's CI on Linux and macOS; this saves ~25 s per check in every project. Decision in new `kit/tools/kit_selftest.sh` (tested). `KIT_SELFTEST=1` forces, `KIT_SELFTEST=0` skips. Inside dev-kit they always run.
- `kit/tools/test_protected_checkout.sh` now runs in `check.sh` (it was never run). `test_lane.sh`'s lane allowlist loses 16 names of scripts that are not in `kit/tools` (one project's own tools, never scanned).
- Docs: `docs/DAILY_BOT.md` folded into `docs/guide/daily-bot.md`; README's Mac runner setup moved to `docs/guide/ci.md`.
- Upgrade: `kit/tools/kit.sh update v1.0.1`, `kit/tools/check.sh` (runs the kit tests once, since kit/ changed). Nothing else to do.
## v1.0.0 (2026-12-01)
- Agent rules in one file any agent reads. `templates/core/CLAUDE.md` is now `templates/core/AGENTS.md` (and `templates/ios/AGENTS.ios.md`). `CLAUDE.md` is a symlink to AGENTS.md for Claude Code. New `templates/core/.gemini/settings.json` points Gemini CLI at AGENTS.md. Antigravity, Codex and Cursor read AGENTS.md directly. No GEMINI.md: Antigravity loads AGENTS.md and GEMINI.md both (rules stack), so a second copy or link would put the rules in the prompt twice.
- New `kit/tools/agent_rules.sh [repo]`: moves an existing CLAUDE.md to AGENTS.md (`git mv` when tracked) and links CLAUDE.md to it. Never deletes rules: a real CLAUDE.md next to AGENTS.md, or any GEMINI.md, is left alone with a note to merge it. `--check` only reports. `install.sh` runs it; `check.sh` runs `--check` in any repo with AGENTS.md or CLAUDE.md, so a project fails its check until it has moved.
- `lint_ops.py` checks AGENTS.md (and CLAUDE.md once when it is a link).
- `KIT_SECRET_ENV_FILES` (kit.env, default `.env.local`): the git-ignored env files whose values the secret scan blocks, the QA dashboard scrubs, `kit.sh contribute` scans with, and tools copy into new worktrees. A project that keeps keys in `.env` sets `KIT_SECRET_ENV_FILES=".env.local .env"`. Only `.env.local` is still sourced into the tools' environment.
- Major version: every project must act (move its rules file) when it upgrades.
- Upgrade: `kit/tools/kit.sh update v1.0.0`, then `kit/tools/agent_rules.sh` (moves CLAUDE.md to AGENTS.md, adds the link; merge and delete any GEMINI.md it names), copy `templates/core/.gemini/settings.json` if you use Gemini CLI, replace the old "CLAUDE.md" wording in your AGENTS.md intro with the template's line, set `KIT_SECRET_ENV_FILES` if your keys live in `.env`, run `kit/tools/check.sh`, commit.

## v0.7.5 (2026-12-01)
- `kit/tools/lane.sh quick -- cmd`: quick jobs (a few seconds: CI gates, status checks) get their own slots (`KIT_LANE_QUICK_SLOTS`, default 10). A full light lane never blocks them. First come, first served among quick jobs. A quick run over `KIT_LANE_QUICK_MAX_S` (default 30) is stopped with its whole process group and exits 124.
- QA dashboard: quick runs show in the Light lane, on top, marked ⚡. The lane line counts them apart from the light slots.
- `kit/tools/lint_ops.py workflows` (part of `all`): every `run:` step of a job that can run on the self-hosted runner (`runs-on` names `self-hosted` or `KIT_MAC_RUNNER`) must go through `kit/tools/lane.sh`. So every job on the Mac shows on the dashboard and queues with local runs. dev-kit's own templates are checked in its tests.
- Templates now pass it. `swift.yml`: gate steps (`swift_gate.sh ci-files`, `ci-check`, new), Xcode select (`kit/ios/select_xcode.sh`, new) and the verdict run quick; Swift tests and recording the Mac pass run light; the layout check runs heavy. `tests.yml`: the secret scan runs light. `daily-data.yml`: the digest runs light.
- Upgrade: `kit/tools/kit.sh update v0.7.5`, then copy the template changes into your `.github/workflows/` (keep your env values) or wrap your own Mac steps in `kit/tools/lane.sh`; `lint_ops.py` fails until you do.

## v0.7.4 (2026-12-01)
- QA dashboard: three even columns on wide screens (one column below 1000 px). The old auto-fit grid left an empty fourth column on a wide window, kept open by the full-width Logs card.
- QA dashboard Open PRs, with `KIT_DASHBOARD_REPOS` unset: every repo of the signed-in gh user (own and org, not archived, pushed in the last `KIT_DASHBOARD_ACTIVE_DAYS`, default 30) that has `kit/VERSION`, i.e. uses dev-kit, found again every 10 min. Before: only the repo it was installed from. Falls back to that repo if none are found or gh fails. A set `KIT_DASHBOARD_REPOS` still wins.
- Upgrade: `kit/tools/kit.sh update v0.7.4`, then `python3 kit/tools/qa_dashboard.py --install-launchagent` (no sudo).

## v0.7.3 (2026-12-01)
- `templates/daily/.github/workflows/daily-data.yml` (opt-in, not installed by default): the daily run's keyed data on the self-hosted runner. It runs the project's `tools/daily_data.sh <out>` and uploads a scrubbed digest as a 2-day artifact for the cloud run. Keys stay on the machine.
- `docs/DAILY_BOT.md`: Mac data via that job instead of device folders or Remote Control (scheduled runs get neither reliably). Allow `*.blob.core.windows.net` for artifact downloads. Real DAU when the server has a seen time. Seed the state file before the first run. Auto mode may block a scheduled run's merges until the owner types "merge N" in its thread.
- Upgrade: optional, `kit/tools/kit.sh update v0.7.3`. To switch a daily run to the Mac data job, copy the workflow, write `tools/daily_data.sh`, and allow the blob host.

## v0.7.2 (2026-12-01)
- `kit/tools/test_lane.sh`: file counts strip the spaces macOS `wc -l` puts before the number. The real cause of the v0.7.0 / v0.7.1 failures on a Mac (Linux CI passed). The light-slot check also waits until the 4th run says it is waiting, not only until 3 have started (it could check too early).
- dev-kit CI runs the kit tests on macOS as well as Linux, and tags a release only after both pass (the `release` job moved into `test.yml`; `release.yml` is now manual only). Mac-only bugs (BSD tools, bash 3.2) go red in the dev-kit PR instead of in a project after the tag.
- `kit/tools/lint_ops.py bash32`: also flags `"$(… wc -l)"` compared as text (`=`, `==`, `!=`) unless piped through `tr -d`.
- Upgrade: `kit/tools/kit.sh update v0.7.2`.

## v0.7.1 (2026-12-01)
- `kit/tools/test_lane.sh`: the nested-log and prune checks use their own log dirs. They counted files in a dir that earlier background test runs could still write to, so they failed on a busy Mac runner.
- Upgrade: `kit/tools/kit.sh update v0.7.1`.

## v0.7.0 (2026-12-01)
- `templates/core/.github/workflows/tests.yml`: `check.sh` runs through `kit/tools/lane.sh light`. On a self-hosted runner the CI job now queues with local runs (Claude sessions, terminal) and shows on the QA dashboard. Steps inside that call `lane.sh light` again take no second slot.
- QA dashboard: each lane row starts with who started it; a GitHub job is a link to its run. One line under each lane title says what it is for (heavy: one run at a time; light: up to N at once).
- Logs for every lane run: `lane.sh` copies a run's stdout and stderr (still printed as before) to `~/qa-logs/lane-<time>-<pid>-<command>.log` (`KIT_QA_LOG_DIR`), keeps the newest 50 (`KIT_LANE_LOG_KEEP`), and names it in the lane status file. `qa.sh` exports `KIT_LANE_LOG` so its own log is named and not copied twice; nested lane runs reuse the parent's log. Commands see pipes, not a terminal (no colour). `run_kit_test.sh` points tests at `${TMPDIR}/kit-test-logs`.
- QA dashboard: tap a lane row to select and tail its log (the blue link still opens the GitHub run). Open PRs stacked under Mac health; lane, health and PR cards scroll; top row 380 px tall on wide screens (Open PRs fills its column).
- README: Future work: Linux self-hosted runner, for a Linux user to build and contribute.
- Upgrade: `kit/tools/kit.sh update v0.7.0`, copy the new `tests.yml` (keep your env values), restart the dashboard (`qa_dashboard.py --install-launchagent`).

## v0.6.3 (2026-12-01)
- `kit/tools/test_kit.sh`: the `kit.sh contribute` check sets a dummy git identity. CI runners have none, so the commit failed (`Author identity unknown`) since v0.6.2 ran self-tests in a clean env.
- `docs/DAILY_BOT.md`: how a daily maintenance agent works on a kit repo (kit step, `check.sh` in-session; iOS add-on: Swift checks only via the Mac runner, label race) and lessons from a running project. No prompt template: each project keeps its own.
- README: step-by-step self-hosted runner set-up (new runner, existing runner, runner outside `~/actions-runners`, turn off).
- README: core vs iOS add-on. Core runs on macOS or Linux; a plain install has no `kit/ios/`; agents ignore iOS/Mac lines without it. Tools table split; macOS-only parts marked. Projects without iOS set `KIT_REQUIRED_CHECKS=tests`.
- Upgrade: optional, `kit/tools/kit.sh update v0.6.3`.

## v0.6.2 (2026-11-29)
- `kit/tools/run_kit_test.sh`: run a kit self-test in a clean environment (`env -i` with PATH, HOME, TMPDIR, LANG, and `KIT_NO_ENV=1`). A project's `kit.env` and other inherited `KIT_*` cannot change the tests. `kit/tools/check.sh` uses it for every kit self-test. Apps that also run those tests should call the same script. Tests: `kit/tools/test_run_kit_test.sh`.
- `kit/ios/test_testflight_guard.sh`: the no-tty check feeds `testflight.sh` `/dev/null` (was hanging `check.sh` when stdin was a pipe).

## v0.6.1 (2026-11-29)
- `kit/tools/test_lint_ops.py`: clear `KIT_LINT_*` at the start so a project's `kit.env` cannot change the fixture results.

## v0.6.0 (2026-11-29)
- `kit/tools/protect_main.sh`: apply a branch ruleset that blocks deletion and force-push, requires the checks in `KIT_REQUIRED_CHECKS` (default `tests` and `swift ready`), blocks direct pushes, and sets no bypass. Dry-run by default; `--apply` writes. Never weakens an existing kit ruleset (unions checks, keeps stricter review rules). Does not edit a ruleset with a different name. On HTTP 403 it says this plan does not enforce rulesets. Tests: `kit/tools/test_protect_main.sh` (fake gh, no network).
- `kit/ios/testflight_beta.py --wait-for-review-slot`: opt-in poll when App Store Connect returns 422 `ANOTHER_BUILD_IN_REVIEW`, then submit. Never withdraws or cancels the other build. Default behaviour is unchanged. `--poll-interval` and `--timeout` are in seconds.
- `kit/tools/lint_ops.py`: unguarded `xcodebuild` / `simctl` / `check_layouts.sh` calls, bash 3.2 empty-array expansions, and changelog date headings (a colon after the date is fine). Optional `KIT_LINT_CHANGELOG_POINTER`, `KIT_LINT_SHELL_DIRS`, `KIT_LINT_HEAVY_ALLOW`. Tests: `kit/tools/test_lint_ops.py`.
- `kit/ios/test_testflight_guard.sh`: confirmation and `--dry-run` for `testflight.sh`. `kit/ios/test_check_layouts.sh` also checks caller cwd, phone order, the dump-token handshake, and the per-phone hard limit. `check_layouts.sh` now uses the caller's tree when invoked from another worktree, and kills a hung phone's process tree at the timeout.
- Upgrade: optional. Set `KIT_REQUIRED_CHECKS` if you want a different required-check list; run `kit/tools/protect_main.sh` (dry-run) then `--apply` after you have checked the plan. Copy is not required for lint_ops or the TestFlight wait flag; `kit/tools/kit.sh update` is enough.

## v0.5.0 (2026-11-28)
- **Upgrade, repos with a self-hosted runner: run `kit/tools/mac_runner.sh enable owner/repo` BEFORE copying the new `tests.yml` / `swift.yml`, or their CI moves to GitHub-hosted.**
- CI runs on GitHub-hosted by default. `tests.yml` and `swift.yml` templates use a self-hosted runner only when the repo is private and its Actions variable `KIT_MAC_RUNNER` is set (value = runner label); `ci-on-github` still sends a PR to GitHub-hosted. Public repos always run on GitHub-hosted. Replaces the hard-coded `mac` label.
- `kit/tools/mac_runner.sh`: private repos only. `register owner/repo [label]` refuses non-private repos and sets `KIT_MAC_RUNNER`; new `enable`, `remove` (unregister + clear variable), `audit` (flags runners on repos that are not private) and `check-here`. Tests: `kit/tools/test_mac_runner.sh` (fake gh, no network).
- `kit/tools/push.sh` refuses to push when this checkout's repo has a runner on the machine and is not private.
- dev-kit's own `tests` and `release` run on GitHub-hosted ubuntu only; `release` loses its `run_on_github` input.
- Removed unused `kit/ios/pick_mac_runner.sh` and the `KIT_RUNNER_LABEL` setting.
- README: "Self-hosted runner (optional, private repos only)".
- Project-neutral wording: README, CHANGELOG and test data no longer name other projects or people.
- `templates/core/CLAUDE.md` merge gate: the owner saying "merge" on a PR means wait for green required checks, then merge without a second ask. Upgrade: copy the line into your CLAUDE.md.

## v0.4.2 (2026-11-27)
- QA dashboard: `KIT_DASHBOARD_REPOS` (owner/repo, space or comma separated) lists open PRs from several repos in one list, newest first, each prefixed with its repo. Empty keeps today's behaviour (this checkout's repo). A repo that fails shows an error line; the others still list.
- QA dashboard lane panels show who started each run: the GitHub job (repo, PR or branch, workflow / job, linked to the run), a Claude session (short id), or a terminal. `KIT_LANE_OWNER` overrides it (e.g. a thread name). `lane.py` records it.
- Upgrade: set it in kit.env, then reinstall the LaunchAgent (`kit/tools/qa_dashboard.py --install-launchagent`) so the agent gets it.

## v0.4.1 (2026-11-27)
- Kit Python tools that read settings (`scan_secrets.py`, `qa_dashboard.py`, `ios/asc_build_number.py`, `ios/release_gate.py`) load the project's `kit.env` themselves (new `kit/tools/kit_env.py`), so `python3 kit/tools/scan_secrets.py` works without a wrapper. Values already in the environment win; `KIT_NO_ENV=1` turns it off. Before, run directly they missed e.g. `KIT_PUBLIC_SETTINGS` and flagged public values.
- Upgrade: none needed. Wrappers that exported kit.env for these tools can go.

## v0.4.0 (2026-11-27)
- Adding `ci-on-github` to a PR that has `run-swift-checks` restarts the Swift check on GitHub-hosted and cancels the run waiting for the Mac.
- The Swift gate label is now `run-swift-checks` (was `ready-to-merge`, which read as "done" while checks were still to run). Upgrade: create the label in your repo and copy the new `swift.yml`.
- CI runs on your self-hosted Mac by default; jobs wait for it if it's asleep. A PR labelled `ci-on-github` runs on GitHub-hosted instead (ubuntu-latest, or xcode-27 for the Swift checks). Pushes to main (tests, release tag) always wait for the Mac. Replaces the Ubuntu pick-runner job, which failed when hosted minutes ran out and could never list runners anyway (the workflow token lacks admin), and drops the duplicate "on Mac" backup jobs from `swift.yml`. No automatic fallback: GitHub has no queue timeout, and anything that checks the Mac needs a poller.
- `tests.yml` templates also run on `labeled`, so adding `ci-on-github` re-runs them.
- New `kit/tools/mac_runner.sh register owner/repo label`: installs a runner for a repo as a launchd service.
- `tests.yml` templates and dev-kit's own CI no longer run `git config --global` (on a self-hosted Mac it would overwrite your git identity); they set GIT_AUTHOR_*/GIT_COMMITTER_* instead.
- dev-kit's own tests and release (tag `v<kit/VERSION>` on merge) run on the Mac too. If the Mac is away, run `release` by hand with `run_on_github` ticked (ubuntu-latest).
- Upgrade: copy the new `tests.yml` / `swift.yml` (keep your label and env values), and `kit/tools/mac_runner.sh register owner/repo <label>` if the repo has no runner. `pick_mac_runner.sh` stays for now; nothing calls it.

## v0.3.4 (2026-11-27)
- `kit/ios/test_swift_gate.sh` runs copies of the gate (swift_gate.sh, mac_pass_check.sh, lib.sh) inside its throwaway repo. v0.3.3's fix was not enough: mac_pass_check.sh reads the repo it lives in, not the current folder, so the test still failed right after a Mac pass on the caller's tree.
- Upgrade: optional (test-only).

## v0.3.3 (2026-11-27)
- `kit/ios/test_swift_gate.sh` runs in a throwaway repo, so a real Mac pass note on the caller's HEAD no longer turns "run" into "skip" (it failed in an iOS project).
- `kit/ios/swift_gate.sh`: the wait message names `KIT_MAC_PASS_CMD` (default `kit/ios/mac_pass.sh`), for projects that keep their own mac_pass.
- `kit/tools/qa_dashboard.py --install-launchagent` puts `KIT_DASHBOARD_TITLE` in the agent's environment; the agent never loaded kit.env, so the page said "QA".
- Upgrade: optional. Set `KIT_MAC_PASS_CMD` if your mac pass isn't `kit/ios/mac_pass.sh`; reinstall the dashboard LaunchAgent to get the title.

## v0.3.2 (2026-11-27)
- iOS add-on is opt-in for kit/ too: `install.sh` copies `kit/ios/` only with `--ios`; `kit.sh update` refreshes `kit/ios/` only in projects that have it, and a project without it has no "local edits". `kit.sh contribute` from such a project keeps dev-kit's `kit/ios/`. New `test_kit.sh`.
- Upgrade: non-iOS projects may `git rm -r kit/ios` after updating.

## v0.3.1 (2026-11-27)
- Core template: removed `docs/company/` (MINUTES.md, STRUCTURE.md) and the MINUTES line in CLAUDE.md. No longer needed.
- Upgrade (optional): `git rm -r docs/company` and drop the MINUTES line from your CLAUDE.md.

## v0.3.0 (2026-11-27)
- `kit/tools/qa.sh`: generic QA entry point (smoke, pr, batch, release NAME / NAME) driven by KIT_QA_* command lists in kit.env; every run takes a lane.sh slot (heavy 1, light 3) so sessions queue; logs to KIT_QA_LOG_DIR.
- `kit/tools/qa_dashboard.py` + `dashboard_url.sh`: QA dashboard, project-neutral (KIT_DASHBOARD_TITLE; simulators only when Xcode is present). Config in ~/.config/kit-qa-dashboard, LaunchAgent com.kit.qa-dashboard.
- `kit/tools/layout_rules.py`: rules-file layout checker. iOS: `kit/ios/check_layouts.sh` simulator driver, `templates/ios/LayoutDump.swift`, `build.sh`, `release_check.sh`, `release_gate.py`.
- Lanes now live in $TMPDIR/kit-lanes, shared by every kit project on the machine.
- Removed stray test lines from v0.1.0 (lane.sh comment, bogus v0.1.1 changelog entry).
- Upgrade: optional. Add KIT_QA_* to kit.env to use qa.sh (see kit.env.example).

## v0.2.1 (2026-11-27)
- check.sh: kit self-tests run without the project's settings (all KIT_* plus whatever kit.env / .env.local exported, and KIT_NO_ENV=1). Fixes worktree test failing in projects with `KIT_MAIN_BRANCH=master`.
- Upgrade: nothing to do.

## v0.2.0 (2026-11-27)
- iOS add-on `kit/ios/`: xcodebuild/simctl wrappers, ship, Mac pass + swift gate + runner pick, TestFlight upload/notes/beta, feedback pull/sort. Settings in kit.env (KIT_XCODE_PROJECT, KIT_SCHEME, KIT_TEST_CMD, KIT_RUNNER_LABEL, KIT_APP_FILE_RE, KIT_UI_FILE_RE).
- `install.sh --ios` adds templates/ios (swift.yml, CLAUDE.md iOS section). Core template gains `tests.yml`.
- `release` workflow: merging a new kit/VERSION to main tags it and makes a GitHub release.
- lib.sh: `KIT_NO_ENV=1` skips loading kit.env/.env.local (tests).
- Upgrade: nothing to do for core-only repos.

## v0.1.0 (2026-11-27)
- First release: commit/push with secret scan, scrub_report, worktree, lane, roll_changelog, check, kit.sh (status/update/contribute), install.sh, core templates, Claude user-settings example.
- Per-repo values in kit.env (KIT_* settings).
