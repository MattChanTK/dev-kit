# dev-kit

Shared tooling, rules and doc layout for small repos worked on with coding agents.

**New here? Read the [guide](docs/guide/README.md)**: how the parts fit together, with diagrams.

Works on macOS or Linux. Core needs bash, git, Python 3 and the `gh` CLI. Nothing in the core is tied to a language, platform or project.

## Core and the iOS add-on (read this first, agents)
- **Core** (`kit/tools/`, `templates/core/`) is what every project gets. It is the default.
- **iOS add-on** (`kit/ios/`, `templates/ios/`) is only for iOS app projects. It needs a Mac with Xcode. A plain `./install.sh <repo>` does not install it; only `--ios` does.
- A project has the add-on only if it has `kit/ios/`. No `kit/ios/`: ignore every iOS, Xcode, Swift, simulator, TestFlight and Mac-runner line in this README, and don't add them.
- Don't assume a Mac. Only the iOS add-on and the optional Mac runner need one; those lines say so.
- Adding the add-on later: copy `kit/ios/` and the `templates/ios/` files from dev-kit at the project's pinned tag (`kit/VERSION`). `kit.sh update` keeps `kit/ios/` from then on.

## How projects use it
Each project vendors `kit/` at a release tag (`kit/VERSION`). Upgrades happen only when that project runs `kit/tools/kit.sh update`, so a new release never disturbs a project by surprise.

- **Start a repo:** `git clone` dev-kit, `git checkout vX.Y.Z`, `./install.sh <repo>`. Adds `kit/` (core only), plus `AGENTS.md`, `kit.env`, `docs/` skeleton, `.gitignore`, `.claude/settings.json`, `.gemini/settings.json` where missing. iOS app: `./install.sh <repo> --ios` also adds `kit/ios/`, the `templates/ios/` files and an iOS section in AGENTS.md.
- **Agent rules, one copy:** the rules live in `AGENTS.md`, which Antigravity, Codex, Cursor and most agents read. `CLAUDE.md` is a symlink to it (Claude Code), and `.gemini/settings.json` sets `context.fileName` to `AGENTS.md` (Gemini CLI). No `GEMINI.md`: Antigravity loads it on top of AGENTS.md, so a copy or link would load the rules twice. `kit/tools/agent_rules.sh` sets this up (moves an existing CLAUDE.md to AGENTS.md); `--check` is part of `check.sh`. Edit AGENTS.md only.
- **Upgrade:** in the project, `kit/tools/kit.sh status` then `kit/tools/kit.sh update [tag]`. Refuses when kit/ has unsent local edits. Keeps `kit/ios/` only where it already exists.
- **Contribute:** fix in the project's kit/, then `kit/tools/kit.sh contribute <branch>` pushes a dev-kit branch based on the pinned tag. Open a PR here; after merge, tag a release.
- **Release:** in the PR, bump `kit/VERSION` and add a `## vX.Y.Z` entry at the top of CHANGELOG.md. On merge, CI runs the kit tests on Linux and macOS, then its `release` job tags it and makes a GitHub release (no tag if either is red; manual fallback: Actions > release > Run workflow). Semver: patch = fix, minor = new tool or option, major = a change a project must act on (renamed setting, moved file).

## What's inside: core (every project)
| Path | What |
|---|---|
| `kit/tools/commit.sh`, `push.sh` | commit only named files with secret scan + attribution; push after listing and scanning |
| `kit/tools/scan_secrets.py` | blocks CLAUDE.local.md / .env.local values (more env files, e.g. `.env`, via `KIT_SECRET_ENV_FILES`), git email, key shapes |
| `kit/tools/agent_rules.sh` | one copy of the agent rules: AGENTS.md, CLAUDE.md a symlink to it; `--check` reports only |
| `kit/tools/scrub_report.py` | scrub keys, tokens, emails, device IDs from logs |
| `kit/tools/worktree.sh` | one worktree per session; prune when merged (squash aware) |
| `kit/tools/lane.sh` | heavy/light run-queue slots so parallel sessions share one machine, plus quick slots (⚡, 30 s cap) for few-second jobs like CI gates; `lint_ops.py workflows` makes every self-hosted CI step use one; each run's output is also saved to `~/qa-logs/lane-*.log` for the dashboard |
| `kit/tools/roll_changelog.py` | keep CHANGELOG under 80 KB |
| `kit/tools/check.sh` | kit tests (via `run_kit_test.sh`) + the repo's `KIT_CHECKS` |
| `kit/tools/run_kit_test.sh` | run one kit self-test in a clean env (no project `kit.env`, no inherited `KIT_*`); apps that run kit tests should call this |
| `kit/tools/kit.sh` | status / update / contribute |
| `kit/tools/qa.sh` | one QA entry point: `smoke`, `pr N`, `batch N…`, `release NAME`; commands from kit.env (a project plugs its own selector in with `KIT_QA_SELECT`); queued through lane.sh; logs to ~/qa-logs; `--print-plan` |
| `kit/tools/qa_dashboard.py`, `dashboard_url.sh` | token-gated LAN page: lane holders and waiters (who started each: GitHub job link, Claude session or terminal; tap a row for its log), log tails, load, open PRs (one list over every recently active repo of yours that uses dev-kit, or over `KIT_DASHBOARD_REPOS`). macOS only: swap, booted simulators (with Xcode), auto-start as a LaunchAgent |
| `kit/tools/protect_main.sh` | apply a branch ruleset: block deletion and force-push, require the checks in `KIT_REQUIRED_CHECKS`, block direct pushes, no bypass. Dry-run default; `--apply` writes. Never weakens an existing kit ruleset. On HTTP 403, says this plan does not enforce rulesets. The default list is `tests` and `swift ready` (iOS); a project without the add-on must set `KIT_REQUIRED_CHECKS=tests` |
| `kit/tools/lint_ops.py` | bash 3.2 empty-array expansions (the bash macOS ships), changelog date headings (optional colon), self-hosted workflow steps outside `lane.sh`, and for iOS projects unguarded `xcodebuild` / `simctl` / `check_layouts.sh`. Config: `KIT_LINT_SHELL_DIRS`, `KIT_LINT_HEAVY_ALLOW`, `KIT_LINT_CHANGELOG`, `KIT_LINT_CHANGELOG_POINTER` |
| `kit/tools/layout_rules.py` | generic layout check: element frames (a dump) against a rules file (required, hidden, flush to an edge, no overlap, equal inset, gap, tap size), orientation-aware |
| `kit/tools/mac_runner.sh` | optional self-hosted Mac runner for a private repo (macOS host only; see below) |
| `templates/core/` | `tests.yml` workflow, AGENTS.md rules (caveman talk, short sessions, worktrees, merge gate), `.gemini/settings.json`, docs skeleton, kit.env.example |
| `templates/daily/` | Opt-in `daily-data.yml`: a daily run's keyed data (admin API, TestFlight) made on the self-hosted runner as a scrubbed artifact ([docs/DAILY_BOT.md](docs/DAILY_BOT.md)) |
| `templates/claude-user-settings.example.json` | `~/.claude/settings.json` autoMode soft_deny + environment pattern |
| `docs/guide/` | the guide: install, session flow, lanes, QA, CI, releases, daily bot, troubleshooting (Mermaid diagrams) |
| `docs/DAILY_BOT.md` | running a daily maintenance agent on a kit repo: kit step, in-session check, iOS add-on Swift gate, lessons |

## What's inside: iOS add-on (`--ios` only; needs a Mac with Xcode)
| Path | What |
|---|---|
| `kit/ios/check_layouts.sh` | simulator driver: phones x text sizes x shots, waits for the app's dump, screenshots, checks with layout_rules.py |
| `kit/ios/build.sh`, `release_check.sh`, `release_gate.py` | unsigned Debug/Release builds with same-SHA stamps; release steps (same SHA, build number vs TestFlight, phone count) |
| `kit/ios/xcodebuild.sh`, `simctl.sh` | lane-guarded wrappers |
| `kit/ios/ship.sh` | build, install, open on the iPhone |
| `kit/ios/mac_pass.sh`, `mac_pass_check.sh`, `swift_gate.sh` | Mac pass git note + `run-swift-checks` label gate |
| `kit/ios/testflight.sh`, `asc_build_number.py`, `testflight_notes.py`, `testflight_beta.py` | upload with build number from App Store Connect; set What to Test (`--lint` checks the text with no network); send to beta (`--wait-for-review-slot` polls when another build is already in review; refuses missing or invalid What to Test; never withdraws a build) |
| `kit/ios/pull_testflight_feedback.py`, `sort_feedback.py` | pull TestFlight feedback into git-ignored feedbacks/ |
| `templates/ios/` | `LayoutDump.swift` (app side of the layout check), `layout_shots.txt`, `layout_rules.json`, `swift.yml` workflow (`swift ready` check), AGENTS.md iOS section, new-testers text |

## Self-hosted Mac runner (optional; macOS host, private repos only)

Skip this unless you want CI on your own Mac. By default all CI runs on GitHub-hosted Linux runners (`ubuntu-latest`). Nothing in dev-kit names a runner or a repo that uses one. The runner tool installs a launchd service, so it works on macOS only.

The kit workflow templates use your runner only when the repo is private and its Actions variable `KIT_MAC_RUNNER` is set (value = runner label). The variable lives in the repo's GitHub settings, not in any file.

Set up (on the Mac, in the repo's checkout):
1. `kit/tools/kit.sh update <latest tag>`.
2. Runner:
   - No runner yet: `kit/tools/mac_runner.sh register owner/repo [label]` (label defaults to `mac`). Refuses a repo that is not private; installs the runner as a launchd service in `~/actions-runners/<repo>`; sets `KIT_MAC_RUNNER`.
   - Runner already in `~/actions-runners/<repo>`: `kit/tools/mac_runner.sh enable owner/repo [label]` (sets the variable only).
   - Runner somewhere else (set up by hand): `gh variable set KIT_MAC_RUNNER --repo owner/repo --body <label>`. Its label is in the repo's Settings > Actions > Runners. `audit` won't see it; to fix, remove it on GitHub and `register` again.
3. Set the variable before step 4 merges, or CI goes to GitHub-hosted.
4. Copy `templates/core/.github/workflows/tests.yml` (runs `check.sh` in a light lane, so it queues with local runs and shows on the QA dashboard) (and `templates/ios/.github/workflows/swift.yml` for iOS) into `.github/workflows/`, keeping your env values. `kit/tools/check.sh`, commit, PR. That PR's CI should run on the Mac.

Turn off: `kit/tools/mac_runner.sh remove owner/repo`, or delete the variable in Settings > Secrets and variables > Actions (runner stays, CI goes to GitHub-hosted).

- The kit workflow templates use the runner only when the repo is private and `KIT_MAC_RUNNER` is set. If the machine is asleep, jobs wait for it. A PR with the `ci-on-github` label runs on GitHub-hosted instead.

Never put a self-hosted runner on a public repo: a pull request from a fork can change the workflow and run any code on that machine. The template check only picks where jobs go; it does not protect the machine. So:
- Before making a repo public: `kit/tools/mac_runner.sh remove owner/repo` (stops, unregisters, clears the variable).
- `kit/tools/mac_runner.sh audit` lists every runner on the machine and flags any whose repo is not private.
- `kit/tools/push.sh` refuses to push from a checkout whose repo has a runner here and is not private.

## Future work (contributions welcome)
- **Linux self-hosted runner.** `mac_runner.sh` is macOS only (launchd, osx-arm64 package). A Linux version would install the runner as a systemd service with the same private-repo guards. Wanted from someone who runs CI on their own Linux box: build it, test it there, open a PR.

Per-repo settings: `kit.env` (tracked). Secrets: `.env.local` (or the files in `KIT_SECRET_ENV_FILES`), `CLAUDE.local.md` (git-ignored). Never commit secrets here.
