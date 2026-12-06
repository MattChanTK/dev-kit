# dev-kit

Shared tooling, rules and doc layout for small repos worked on with coding agents.

**New here? Read the [guide](docs/guide/README.md)**: how the parts fit together, with diagrams.

Works on macOS or Linux. Core needs bash, git, Python 3 and the `gh` CLI. Nothing in the core is tied to a language, platform or project.

## Core and add-ons (read this first, agents)
| Part | Folder | Who gets it | Use it when |
|---|---|---|---|
| **Core** | `kit/tools/`, `templates/core/` | every project (default) | always: commit, push, worktrees, lanes, check, QA, kit updates |
| **Ops add-on** | `kit/ops/`, `templates/ops/` | `--ops`, or with `--ios` | one machine runs this project's sessions or CI: the QA dashboard, a self-hosted runner, the daily-data job. One project per machine is enough for the dashboard (it shows every kit repo). |
| **iOS add-on** | `kit/ios/`, `templates/ios/` | `--ios` only; needs a Mac with Xcode | an iOS app: builds, Swift gate, layout check, TestFlight |

- A project has an add-on only if it has its folder (`kit/ops/`, `kit/ios/`). Folder missing: ignore every line in this README, the guide and AGENTS.md about that add-on (dashboard, runner, daily data; or iOS, Xcode, Swift, simulator, TestFlight), and don't add them unasked.
- Don't assume a Mac. Only the iOS add-on and `setup_mac_runner.sh` need one; those lines say so. Core (lanes and the push guard included) runs on macOS or Linux.
- Adding an add-on later: `./install.sh` won't touch an existing `kit/`; copy `kit/<addon>/` (and its `templates/<addon>/` files) from dev-kit at the project's pinned tag (`kit/VERSION`). `kit.sh update` keeps it from then on. Dropping ops: `kit/tools/kit.sh update --no-ops`.

## How projects use it
Each project vendors `kit/` at a release tag (`kit/VERSION`). Upgrades happen only when that project runs `kit/tools/kit.sh update`, so a new release never disturbs a project by surprise.

- **Start a repo:** `git clone` dev-kit, `git checkout vX.Y.Z`, `./install.sh <repo>`. Adds `kit/` (core only), plus `AGENTS.md`, `kit.env`, `docs/` skeleton, `.gitignore`, `.claude/settings.json`, `.gemini/settings.json` where missing. `--ops` also adds `kit/ops/` (QA dashboard). iOS app: `--ios` also adds `kit/ios/` and `kit/ops/`, the `templates/ios/` files (including `kit.ios.env`, the iOS settings) and an iOS section in AGENTS.md.
- **Agent rules, one copy:** the rules live in `AGENTS.md`, which Antigravity, Codex, Cursor and most agents read. `CLAUDE.md` is a symlink to it (Claude Code), and `.gemini/settings.json` sets `context.fileName` to `AGENTS.md` (Gemini CLI). No `GEMINI.md`: Antigravity loads it on top of AGENTS.md, so a copy or link would load the rules twice. `kit/tools/agent_rules.sh` sets this up (moves an existing CLAUDE.md to AGENTS.md); `--check` is part of `check.sh`. Edit AGENTS.md only.
- **Upgrade:** in the project, `kit/tools/kit.sh status` then `kit/tools/kit.sh update [tag]`. Refuses when kit/ has unsent local edits. Keeps `kit/ios/` and `kit/ops/` only where they already exist (`kit/ops/` is also added for kits from before v1.1.0); `--no-ops` leaves it out.
- **Contribute:** fix in the project's kit/, then `kit/tools/kit.sh contribute <branch>` pushes a dev-kit branch based on the pinned tag. Open a PR here; after merge, tag a release.
- **Release:** in the PR, bump `kit/VERSION` and add a `## vX.Y.Z` entry at the top of CHANGELOG.md. On merge, CI runs the kit tests on Linux and macOS, then its `release` job tags it and makes a GitHub release (no tag if either is red; manual fallback: Actions > release > Run workflow). Semver: patch = fix, minor = new tool or option, major = a change a project must act on (renamed setting, moved file).

## What's inside: core (every project)
| Path | What |
|---|---|
| `kit/tools/commit.sh`, `push.sh` | commit only named files with secret scan; optional `KIT_ATTRIBUTION` trailer (opt-in); push after listing and scanning |
| `kit/tools/scan_secrets.py` | blocks CLAUDE.local.md / .env.local values (more env files, e.g. `.env`, via `KIT_SECRET_ENV_FILES`), git email, key shapes |
| `kit/tools/agent_rules.sh` | one copy of the agent rules: AGENTS.md, CLAUDE.md a symlink to it; `--check` reports only |
| `kit/roles/staff-engineer.md` | optional working template: one lead agent session (Staff Engineer) with written authority to approve plans, push and PRs and review code; the owner keeps merges, paid actions, accounts. Off until the owner names one ([guide](docs/guide/staff-engineer.md)) |
| `kit/tools/scrub_report.py` | scrub keys, tokens, emails, device IDs from logs |
| `kit/tools/worktree.sh` | one worktree per session; prune when merged (squash aware) |
| `kit/tools/lane.sh` | heavy/light run-queue slots so parallel sessions share one machine, plus quick slots (⚡, 30 s cap) for few-second jobs like CI gates; `lint_repo.py workflows` makes every self-hosted CI step use one; each run's output is also saved to `~/qa-logs/lane-*.log` for the dashboard |
| `kit/tools/roll_changelog.py` | keep CHANGELOG under 80 KB |
| `kit/tools/check.sh` | the repo's `KIT_CHECKS`, or `suites.conf` suites when that file exists; plus kit self-tests (via `run_kit_test.sh`) when `kit/` changed on this branch (`kit_selftest.sh`; `KIT_SELFTEST=1` forces) |
| `kit/tools/ci_suites.sh` | optional repo-root `suites.conf`: each suite owns folders; a diff runs the owners of its files plus `always` suites (`why <file>` explains). No file: `check.sh` runs every `KIT_CHECKS` line, as before. Unowned path, push to main, release tag, or manual run: every suite. Old `path` globs, `ci_lanes.sh` and `lanes.conf` still work until v1.8.0 |
| `kit/tools/run_kit_test.sh` | run one kit self-test in a clean env (no project `kit.env`, no inherited `KIT_*`); apps that run kit tests should call this |
| `kit/tools/kit.sh` | status / update / contribute |
| `kit/tools/qa.sh` | one QA entry point: `smoke`, `pr N`, `batch N…`, `release NAME` (clean tree, stops at the first failure); commands from kit.env (a project plugs its own selector in with `KIT_QA_SELECT`); queued through lane.sh; logs to ~/qa-logs; `--print-plan` |
| `kit/tools/protect_main.sh` | apply a branch ruleset: block deletion and force-push, require the checks in `KIT_REQUIRED_CHECKS`, block direct pushes, no bypass. Dry-run default; `--apply` writes. Never weakens an existing kit ruleset. On HTTP 403, says this plan does not enforce rulesets. The default list is `tests` and `swift ready` (iOS); a project without the add-on must set `KIT_REQUIRED_CHECKS=tests` |
| `kit/tools/lint_repo.py` | bash 3.2 empty-array expansions (the bash macOS ships), changelog date headings (optional colon), self-hosted workflow steps outside `lane.sh`, and for iOS projects unguarded `xcodebuild` / `simctl` / `check_layouts.sh`. Config: `KIT_LINT_SHELL_DIRS`, `KIT_LINT_HEAVY_ALLOW`, `KIT_LINT_CHANGELOG`, `KIT_LINT_CHANGELOG_POINTER` |
| `kit/tools/layout_rules.py` | generic layout check: element frames (a dump) against a rules file (required or one-of, hidden, flush to an edge, no overlap, equal inset, gap, match, tap size; shared sets, rules only when an id is or isn't on screen), orientation-aware; `--probe` for a settled dump |
| `kit/tools/runner_guard.sh` | push.sh's guard: refuse a push from a checkout whose repo has a self-hosted runner here and is not private |
| `kit/tools/lane_shared.py` | one run queue for every user of a Mac: `lane.sh` and the QA dashboard use `/Users/Shared/kit-lanes` when it exists (made by `setup_mac_runner.sh --user`); safe against files another user plants there |
| `kit/tools/ci_runner.sh` | `pick`: the tests workflow's `where` job sends CI to your self-hosted Mac when it is online, GitHub-hosted when it is offline (needs repo secret `KIT_RUNNER_STATUS_TOKEN`); public repos and fork PRs always GitHub-hosted |
| `templates/core/` | `tests.yml` workflow, AGENTS.md rules (caveman talk, short sessions, worktrees, merge gate), `.gemini/settings.json`, docs skeleton, kit.env.example |
| `templates/claude-user-settings.example.json` | `~/.claude/settings.json` autoMode soft_deny + environment pattern |
| `docs/guide/` | the guide: install, session flow, lanes, QA, CI, releases, daily bot, troubleshooting (Mermaid diagrams) |

## What's inside: ops add-on (`--ops`, or with `--ios`)
One machine shared by parallel sessions and CI. Lanes and the runner push guard stay in core. Several projects on one machine need it in only one of them: the dashboard shows every kit repo's lanes and PRs. Drop it with `kit/tools/kit.sh update --no-ops`.

| Path | What |
|---|---|
| `kit/ops/qa_dashboard.py`, `dashboard_url.sh` | token-gated LAN page: lane holders and waiters (who started each: GitHub job link, Claude session or terminal; tap a row for its log), log tails, load, open PRs (one list over every recently active repo of yours that uses dev-kit, or over `KIT_DASHBOARD_REPOS`). macOS only: swap, booted simulators (with Xcode), auto-start as a LaunchAgent |
| `kit/ops/setup_mac_runner.sh` | optional self-hosted Mac runner for a private repo: register, enable, remove, audit (macOS host only; [guide: CI](docs/guide/ci.md)) |
| `templates/ops/` | Opt-in `daily-data.yml`: a daily run's keyed data (admin API, TestFlight) made on the self-hosted runner as a scrubbed artifact ([guide: daily bot](docs/guide/daily-bot.md)) |

## What's inside: iOS add-on (`--ios` only; needs a Mac with Xcode)
| Path | What |
|---|---|
| `kit/ios/check_layouts.sh` | simulator driver: phones x text sizes x shots (sizes per shot line allowed), waits for the app's dump, screenshots, checks with layout_rules.py; session mode (`KIT_LAYOUT_SESSION=1`): one launch per phone, shots stepped through a command file |
| `kit/ios/build.sh`, `release_check.sh`, `release_gate.py` | unsigned Debug/Release builds with same-SHA stamps; release steps (same SHA, build number vs TestFlight, phone count) |
| `kit/ios/xcodebuild.sh`, `simctl.sh` | lane-guarded wrappers |
| `kit/ios/ship.sh` | build, install, open on the iPhone |
| `kit/ios/mac_pass.sh`, `mac_pass_check.sh`, `swift_gate.sh` | Mac pass git note + `run-swift-checks` label gate |
| `kit/ios/testflight.sh`, `asc_build_number.py`, `testflight_notes.py`, `testflight_beta.py` | upload with build number from App Store Connect; set What to Test (`--lint` reports the recommended template, no network); send to beta (`--wait-for-review-slot` polls when another build is already in review; refuses a missing What to Test; optional `KIT_WHAT_TO_TEST_LINT=1` enforces the recommended template; never withdraws a build) |
| `kit/ios/pull_testflight_feedback.py`, `sort_feedback.py` | pull TestFlight feedback into git-ignored feedbacks/ |
| `templates/ios/` | `LayoutDump.swift` (app side of the layout check), `layout_shots.txt`, `layout_rules.json`, `swift.yml` workflow (`swift ready` check), AGENTS.md iOS section, new-testers text, `kit.ios.env` (commented iOS settings, copied to the project root by `--ios`; read after `kit.env` when `kit/ios/` is installed) |

## Self-hosted Mac runner (optional; macOS host, private repos only)
Off by default: CI runs on GitHub-hosted Linux. Setup, guards and the never-on-a-public-repo rule: [guide: CI](docs/guide/ci.md).

## Future work (contributions welcome)
- **Linux self-hosted runner.** `setup_mac_runner.sh` is macOS only (launchd, osx-arm64 package). A Linux version would install the runner as a systemd service with the same private-repo guards. Wanted from someone who runs CI on their own Linux box: build it, test it there, open a PR.

Per-repo settings: `kit.env` (tracked), plus `kit.ios.env` for the iOS add-on (read after `kit.env`, so it wins on a key in both). Secrets: `.env.local` (or the files in `KIT_SECRET_ENV_FILES`), `CLAUDE.local.md` (git-ignored). Never commit secrets here.
