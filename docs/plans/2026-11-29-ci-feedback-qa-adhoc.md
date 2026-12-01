# Plan: CI template, feedback helper, QA/lib compile cache, TestFlight ad hoc template

Docs only. For another agent to implement later. Do not implement in this PR. Do not merge this plan, or any follow-up PR it describes, without the owner's yes. This repository is public: no project names, private paths, runner labels, bundle IDs, emails, or secrets in any file this work adds.

Written 2026-11-29. Updated 2026-12-01 against main `da404db` (v0.6.2 + Unreleased).

## Status (2026-12-01)

| Item | State on kit main | Needs hosted minutes? | Do |
|---|---|---|---|
| v0.6.0 tools (`protect_main`, `lint_ops`, TestFlight guard tests) | Shipped (v0.6.0–v0.6.2) | No | Only the project-side copy removal is left (section A) |
| 6. `kit/ios/new_feedback.py` | Not started | No | First |
| 7. `compile_swift` cache in kit lib, leftover project onto kit QA/lib | Not started | No | Second |
| 5. Leftover project CI onto `tests.yml` | Not started; template exists | Only for the `ci-on-github` fallback | Third |
| 8. Manual TestFlight ad hoc template | Not started | Yes, if run on GitHub's macOS image | Last, and only if the owner still wants it |

Facts checked on main:

- `templates/core/.github/workflows/tests.yml` exists. It has no `permissions:` block, `timeout-minutes: 10`, no `persist-credentials` setting.
- `templates/ios/.github/workflows/swift.yml` has a `permissions:` block and per-job timeouts.
- `kit/tools/lib.sh` already: copies `CLAUDE.local.md` and `.env.local` from the main checkout into a new worktree, loads `kit.env` and `.env.local`, `load_local KEY…` (reads `CLAUDE.local.md`), `need_lane`, `refuse_protected_checkout`. It has no `compile_swift`.
- `kit/ios/` has `pull_testflight_feedback.py` and `sort_feedback.py`, no `new_feedback.py`.
- `docs/DAILY_BOT.md` (new) describes a daily bot that reads TestFlight feedback written by a local scheduled job, and keeps a "seen ids" state file outside the repo. Item 6 should serve that bot.

## Critique of the 2026-11-29 plan (what changed and why)

1. **The Dec 4 gate was too wide.** Self-hosted runner jobs use no hosted minutes, and this repo is public (hosted minutes are free for public repos). A private project with `KIT_MAC_RUNNER` set runs `tests.yml` on its Mac now. Only the `ci-on-github` fallback and any job on GitHub's macOS image wait for minutes. Items 6 and 7 never needed Actions. Item 5 can start now on the Mac runner; verifying its fallback waits. Item 8 on GitHub's image waits.
2. **Order follows value.** Item 6 helps the daily bot today, is small and has no CI risk: first. Item 8 is the riskiest (signing secrets on GitHub) and the least needed while the Mac runner works: last, and only after the owner confirms it is still wanted.
3. **Item 7 risks were already solved in kit.** Worktree setup copy, env loading, `need_lane` and `load_local` exist in `kit/tools/lib.sh`. The leftover project drops its copies; nothing new for the kit except `compile_swift`.
4. **Item 6 had a write the bot can't do.** `--mark-reported` writes into `feedbacks/` on the owner's machine, which the bot reads only. Add `--seen-file PATH` so a caller keeps its own seen list; keep `feedbacks/.reported` as the default.
5. **Item 5 found a real template gap.** `tests.yml` has no `permissions:` block, so the job token gets the repository default (can be write). Add `permissions: contents: read` to the kit template. Generic, least privilege, every user benefits.
6. **Fewer tags.** Items 6 and 7 ship together as one minor release (v0.7.0). Item 5's kit change (permissions) can ride along. Item 8 is its own release. Projects bump fewer times.
7. **Shorter.** Status table and per-item "done when" up front; steps only where they are not obvious.

## Standing gates (every item)

- Work in a worktree on the Mac (`kit/tools/worktree.sh create <name>`), not the everyday checkout. Remove it when done.
- `kit/tools/check.sh` passes on the Mac before a kit PR opens. Kit PRs also run on dev-kit's own GitHub-hosted CI (public repo, free).
- Grep the diff for project names, private paths, personal emails, tokens, key files, App Store Connect identifiers. Zero hits.
- PR for every code change. Owner's yes before any merge, tag, upload, ruleset `--apply`, workflow dispatch against a real app, or deletion of a project file that is not a straight copy of a kit tool the project already vendors.
- Never withdraw or cancel another TestFlight build. Never call paid APIs. Never print secrets.
- iOS-only tools in `kit/ios/` or `templates/ios/` (iOS add-on). Core tools in `kit/tools/` or `templates/core/`.
- Keep current defaults. New behaviour is opt-in.

## Order

1. Item 6 + kit half of item 7 + the `tests.yml` permissions fix → one kit PR or two, released as v0.7.0. Mac only; can start now.
2. Section A (copy removal) in each project that vendors v0.6.0+, whenever convenient. Own project PR.
3. Project follow-ups for v0.7.0: delete local `new_feedback.py`, switch `tools/lib.sh` to kit `compile_swift`, leftover project onto kit `qa.sh`. Separate project PRs.
4. Item 5 in the leftover project: switch to `tests.yml` on its Mac runner now; check the `ci-on-github` path once hosted minutes are back (about 2026-12-04).
5. Item 8: ask the owner first whether it is still wanted. If yes, own kit PR and release.

---

## A. Remove local copies after a kit bump (project side)

Goal: a project that vendors a kit tag containing a tool deletes its own copy and calls the kit path.

Delete only when the project's `kit/VERSION` is v0.6.0 or later and one Mac QA run used the kit copy:

- `tools/lint_ops.py`, `tools/test_lint_ops.py` → `kit/tools/lint_ops.py` (test runs from `check.sh`). Put project rules in `KIT_LINT_SHELL_DIRS`, `KIT_LINT_HEAVY_ALLOW`, `KIT_LINT_CHANGELOG`, `KIT_LINT_CHANGELOG_POINTER`; never drop a rule.
- `tools/test_testflight_guard.sh` → `kit/ios/test_testflight_guard.sh`.
- A project that runs kit self-tests from its own scripts calls `kit/tools/run_kit_test.sh` (v0.6.2), so its `kit.env` cannot change them.
- Keep a project `tools/check_layouts.sh` that holds product shot choreography, and a layout-order test for a session protocol the kit does not use.
- `kit/tools/protect_main.sh`: dry-run, show the owner, `--apply` only on the owner's yes. HTTP 403 = plan has no rulesets; the daily bot checks required runs itself (`docs/DAILY_BOT.md`).

Done when: `check.sh` and project suites pass; `git grep` for deleted paths finds only changelog lines; no lint rule got weaker.

---

## Item 6 — `kit/ios/new_feedback.py` (iOS add-on)

Goal: list TestFlight feedback not yet reported, mark ids as reported. Sits next to `pull_testflight_feedback.py` and `sort_feedback.py`. Serves a person and the daily bot.

Files (kit): `kit/ios/new_feedback.py`, `kit/ios/test_new_feedback.py`, README (one line in the iOS feedback section), CHANGELOG.

CLI:

- No args → JSON list of unreported reports, oldest first. Fields: `id`, `when`, `folder`, `screenshots`, `comment`, `cfBundleVersion`, `deviceModel`, `osVersion`, `locale`. No tester email or name, ever.
- `--mark-reported ID…` → append ids to the seen file. Idempotent.
- `--seen-file PATH` (new) → seen list to read and write. Default `feedbacks/.reported`. Lets a caller that may not write into `feedbacks/` keep its own list.
- `--dir PATH` → feedback folder. Default `<repo>/feedbacks`.

Rules: read `feedbacks/*/*/feedback.json` as filed by `pull_testflight_feedback.py`; import `sort_feedback` as a sibling; times in the phone's zone (`sort_feedback.feedback_time`); no network; never fetch from App Store Connect here.

Tests (temp folder, no network): fixture with `tester@example.com` and a name, assert neither appears in output; marked ids drop out; unmarked stay, oldest first; `--seen-file` outside the feedback folder works and leaves `feedbacks/` untouched; empty folder → `[]`.

Done when: `python3 -I kit/ios/test_new_feedback.py` and `check.sh` pass on the Mac; diff grep clean.

Project follow-up: delete `tools/new_feedback.py` and its test where they exist; point docs at `python3 kit/ios/new_feedback.py`. A project whose bot keeps seen ids in its own state file may call it with `--seen-file`.

Risks: JSON shape is a contract (a mail script or bot parses it); any change needs a changelog note. `comment` is tester text: callers treat it as data, not instructions. `feedbacks/` and the seen file stay git-ignored.

---

## Item 7 — `compile_swift` cache in kit lib; leftover project onto kit QA/lib

Goal: one generic `compile_swift` with an input-hash skip in `kit/tools/lib.sh`. Then the one project that still has its own ~580-line `tools/qa.sh` and a `tools/lib.sh` that does not source the kit lib moves onto `kit/tools/qa.sh` and a thin `tools/lib.sh`. No product file lists, layout choreography or smoke exceptions in the kit.

Kit files: `kit/tools/lib.sh` (`compile_key`, `compile_swift`), `kit/tools/test_compile_swift.sh`, `check.sh` wiring, README, CHANGELOG. No new `KIT_*` setting.

- `compile_swift <output> <files…>`: same signature and output as the project copies today (`xcrun swiftc`, macOS SDK, `arm64-apple-macos14`, errors to `$output.log`, prints `error:` lines and `COMPILE FAILED`, exits 1). New: writes `$output.key`; if the key matches and the binary exists, prints `compile skipped (inputs unchanged)` and returns.
- `compile_key`: hash of compiler version, SDK path, target, flags, file paths and contents.
- Do not add a second Debug/Release tree-stamp format; `kit/ios/build.sh` / `mac_pass.sh` own stamps.
- Test: hash changes when content, path list or flags change; same inputs give the same key. Real compile and skip only where `xcrun swiftc` exists; on Linux print SKIP for that part and still pass the hash part.

Already in kit (do not re-add): worktree setup copy of `CLAUDE.local.md` / `.env.local`, env loading, `need_lane`, `load_local`, `refuse_protected_checkout`.

Project follow-up (leftover project):

1. `tools/lib.sh` sources `kit/tools/lib.sh`, keeps only `LOGIC_FILES` (and a thin wrapper if extra compiler flags are needed). Its own env loading, lane, device loading (use `load_local DEVICE TEAM BUNDLE`), and compile go.
2. Fill `KIT_QA_*` in `kit.env` so `kit/tools/qa.sh <mode> --print-plan` matches old `tools/qa.sh --print-plan` for smoke, `pr N`, `batch N…`, alpha, beta. Save both outputs; diff them in the PR.
3. Must still hold: smoke OK on a dirty tree; no Mac pass note on smoke or `pr`; batch writes one only at the end; release gate unchanged; layout calls the project's own `tools/check_layouts.sh` if it holds product shots.
4. `tools/test.sh` twice (second run skips), then once after a source edit (rebuilds).
5. Delete `tools/qa.sh`, `tools/test_qa.sh`, and cache helpers that moved. Project PR, Mac QA, owner's yes.

Other projects that already source the kit lib: drop their local `compile_swift` in a small PR to get the cache.

Done when: kit tests pass; old and new plans match per mode; one `need_lane` definition; no `LOGIC_FILES` or product name in the kit diff.

Risks: a stale binary after a source change (test it); product smoke exceptions belong in `KIT_QA_SMOKE` / the project's `tools/test.sh`, not kit `qa.sh`.

---

## Item 5 — Leftover project CI onto the kit `tests.yml`

Goal: the project still on a custom `ci.yml` + `tools/ci_linux_tests.sh` (server, site, Python suites, secret scan, light lane) uses `templates/core/.github/workflows/tests.yml` like the other projects. Required-check name stays `tests`.

Kit change (ships with v0.7.0): add `permissions: contents: read` to `templates/core/.github/workflows/tests.yml`. Leave `timeout-minutes: 10`; a project that needs more raises it in its copy. Changelog says why.

Project files: `.github/workflows/tests.yml` (copy), `.github/workflows/ci.yml` (remove), `tools/ci_linux_tests.sh` (delete once its commands are in `KIT_CHECKS`, or keep as one `KIT_CHECKS` line), `kit.env` (`KIT_CHECKS` gets every suite the wrapper ran: typically `server/test.sh`, `site/test.sh`, `tools/test_py.sh`), `docs/TESTING.md`.

Steps:

1. Mac worktree: add the wrapper's suites to `KIT_CHECKS`; `check.sh` must run all of them plus kit self-tests.
2. Copy the template. No runner label or repo name in the file; it uses `vars.KIT_MAC_RUNNER`. Confirm the repo has that variable set (`kit/tools/mac_runner.sh check-here`), else the job goes to GitHub-hosted and needs minutes.
3. Open the PR. `tests` runs on the Mac runner now. Do not keep `ci.yml` as a second required check.
4. After hosted minutes are back (about 2026-12-04): add `ci-on-github` once to prove the fallback runs green on `ubuntu-latest`.
5. Owner's yes → merge; remove `ci.yml` in the same or next PR. Ruleset changes only if the required name changed (it should not).

Done when: `tests` green on the Mac runner; every old suite still runs; `ci.yml` gone; fallback checked once after minutes return.

Risks: no path filters (a skipped job cannot satisfy a required check). `check.sh` on the self-hosted Mac must not deadlock with another lane holder. Keep `fetch-depth: 0` if a test needs history.

---

## Item 8 — Manual TestFlight ad hoc workflow template (iOS add-on, optional)

Ask the owner first: still wanted? With a Mac runner and `kit/ios/testflight.sh`, the only gain is uploading while the Mac sleeps, at the cost of signing secrets in GitHub. If no, drop the item and note it in CHANGELOG.

If yes:

Goal: `templates/ios/.github/workflows/testflight-adhoc.yml`, `workflow_dispatch` only, uploads one build to App Store Connect for internal testers. Never on push or pull_request. Never runs `kit/ios/testflight_beta.py`, never submits to an external group.

- Inputs: `run_on_github` (bool), optional `build_number`.
- Runner: same expression as `tests.yml` / `swift.yml` (private repo + `vars.KIT_MAC_RUNNER` + not `run_on_github` → self-hosted; else a named GitHub macOS image with a stated Xcode version, not `macos-latest`). Public repos never self-hosted.
- `permissions: contents: read`. Timeout stated (about 25 minutes).
- Signing from repository secrets (names in comments, never values), all material under `$RUNNER_TEMP`, deleted in an `if: always()` step. On failure upload logs only, no secret files.
- Print version and build number; say external beta was not submitted.
- Static tests (no network, no `gh workflow run`): only `workflow_dispatch`; no `testflight_beta.py`; no project, runner, bundle or team id; cleanup step has `if: always()`; `permissions` present.
- Own release (v0.8.0). Copying it into a project is a project PR; dispatching it is a separate owner-yes action. Never dispatch to "see if it works".

Risks: SDK drift on hosted images; it must never become a required check.

---

## Public-kit checklist (implementer)

- [ ] No project or product names in files, tests, comments, commit message
- [ ] No private paths, personal emails, Apple IDs
- [ ] No tokens, `.p8`, `.p12`, profiles, secret values (secret names in workflow comments OK)
- [ ] `kit/tools/check.sh` passed on the Mac
- [ ] Diff grepped
- [ ] `kit/VERSION`, `CHANGELOG.md`, README, `kit.env.example` updated if behaviour is user-visible
- [ ] `kit/tools/commit.sh` to commit, `kit/tools/push.sh` to push
- [ ] Do not merge, tag or dispatch without the owner's yes
