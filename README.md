# dev-kit

Shared tooling, rules and doc layout for Matthew's repos (harvested from Aestro, 2026-11-27).

## How projects use it
Each project vendors `kit/` at a release tag (`kit/VERSION`). Upgrades happen only when that project runs `kit/tools/kit.sh update`, so a new release never disturbs a project by surprise.

- **Start a repo:** `git clone` dev-kit, `git checkout vX.Y.Z`, `./install.sh <repo>` (add `--ios` for an iOS app: adds `kit/ios/` and iOS templates; `kit.sh update` keeps `kit/ios/` only where it exists). Adds `kit/`, plus `CLAUDE.md`, `kit.env`, `docs/` skeleton, `.gitignore`, `.claude/settings.json` where missing.
- **Upgrade:** in the project, `kit/tools/kit.sh status` then `kit/tools/kit.sh update [tag]`. Refuses when kit/ has unsent local edits.
- **Contribute:** fix in the project's kit/, then `kit/tools/kit.sh contribute <branch>` pushes a dev-kit branch based on the pinned tag. Open a PR here; after merge, tag a release.
- **Release:** in the PR, bump `kit/VERSION` and add a `## vX.Y.Z` entry at the top of CHANGELOG.md. On merge, the `release` workflow tags it and makes a GitHub release (needs Actions minutes; else tag by hand). Semver: patch = fix, minor = new tool or option, major = a change a project must act on (renamed setting, moved file).

## What's inside
| Path | What |
|---|---|
| `kit/tools/commit.sh`, `push.sh` | commit only named files with secret scan + attribution; push after listing and scanning |
| `kit/tools/scan_secrets.py` | blocks CLAUDE.local.md / .env.local values, git email, key shapes |
| `kit/tools/scrub_report.py` | scrub keys, tokens, emails, UDIDs from logs |
| `kit/tools/worktree.sh` | one worktree per session; prune when merged (squash aware) |
| `kit/tools/lane.sh` | heavy/light run-queue slots so parallel sessions share a Mac |
| `kit/tools/roll_changelog.py` | keep CHANGELOG under 80 KB |
| `kit/tools/check.sh` | kit tests + the repo's `KIT_CHECKS` |
| `kit/tools/kit.sh` | status / update / contribute |
| `kit/tools/qa.sh` | one QA entry point: `smoke`, `pr N`, `batch N…`, `release NAME`; commands from kit.env; queued through lane.sh; logs to ~/qa-logs; `--print-plan` |
| `kit/tools/qa_dashboard.py`, `dashboard_url.sh` | token-gated LAN page: lane holders and waiters (and who started each: GitHub job, Claude session or terminal), log tails, load and swap, open PRs (one list over `KIT_DASHBOARD_REPOS`), booted simulators when Xcode is there; LaunchAgent install |
| `kit/tools/mac_runner.sh` | `register owner/repo label`: adds a self-hosted Mac runner for a repo (launchd service) |
| `kit/tools/layout_rules.py` | generic layout check: element frames (a dump) against a rules file (required, hidden, flush to an edge, no overlap, equal inset, gap, tap size), orientation-aware |
| `kit/ios/check_layouts.sh` | simulator driver: phones x text sizes x shots, waits for the app's dump, screenshots, checks with layout_rules.py |
| `kit/ios/build.sh`, `release_check.sh`, `release_gate.py` | unsigned Debug/Release builds with same-SHA stamps; release steps (same SHA, build number vs TestFlight, phone count) |
| `kit/ios/xcodebuild.sh`, `simctl.sh` | lane-guarded wrappers |
| `kit/ios/ship.sh` | build, install, open on the iPhone |
| `kit/ios/mac_pass.sh`, `mac_pass_check.sh`, `swift_gate.sh` | Mac pass git note + `run-swift-checks` label gate (`pick_mac_runner.sh` is unused since v0.4.0) |
| `kit/ios/testflight.sh`, `asc_build_number.py`, `testflight_notes.py`, `testflight_beta.py` | upload with build number from App Store Connect; notes; send to beta |
| `kit/ios/pull_testflight_feedback.py`, `sort_feedback.py` | pull TestFlight feedback into git-ignored feedbacks/ |
| `templates/ios/` | `LayoutDump.swift` (app side of the layout check), `layout_shots.txt`, `layout_rules.json`, `swift.yml` workflow (`swift ready` check), CLAUDE.md iOS section, new-testers text |
| `templates/core/` | `tests.yml` workflow, CLAUDE.md rules (caveman talk, short sessions, worktrees, merge gate), docs skeleton, kit.env.example |
| `templates/claude-user-settings.example.json` | `~/.claude/settings.json` autoMode soft_deny + environment pattern |

Not harvested (Aestro-only): its test selection map and compile cache. A project plugs its own selector in with KIT_QA_SELECT.

Mac-first CI: every workflow job runs on your self-hosted Mac. If the Mac is asleep, jobs wait for it (GitHub has no queue timeout or runner fallback). To run a PR on GitHub-hosted instead, add the `ci-on-github` label (an agent can too, when the Mac is asleep or busy). Adding it restarts `tests`, and the Swift check too when `run-swift-checks` is on. Pushes to main have no PR, so they wait for the Mac. Personal accounts have no shared runners: `kit/tools/mac_runner.sh register owner/repo mac` once per repo.

Per-repo settings: `kit.env` (tracked). Secrets: `.env.local`, `CLAUDE.local.md` (git-ignored). Never commit secrets here.
