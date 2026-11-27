# dev-kit

Shared tooling, rules and doc layout for Matthew's repos (harvested from Aestro, 2026-11-27).

## How projects use it
Each project vendors `kit/` at a release tag (`kit/VERSION`). Upgrades happen only when that project runs `kit/tools/kit.sh update`, so a new release never disturbs a project by surprise.

- **Start a repo:** `git clone` dev-kit, `git checkout vX.Y.Z`, `./install.sh <repo>` (add `--ios` for an iOS app). Adds `kit/`, plus `CLAUDE.md`, `kit.env`, `docs/` skeleton, `.gitignore`, `.claude/settings.json` where missing.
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
| `kit/ios/xcodebuild.sh`, `simctl.sh` | lane-guarded wrappers |
| `kit/ios/ship.sh` | build, install, open on the iPhone |
| `kit/ios/mac_pass.sh`, `mac_pass_check.sh`, `swift_gate.sh`, `pick_mac_runner.sh` | Mac pass git note + `ready-to-merge` label gate; self-hosted Mac first |
| `kit/ios/testflight.sh`, `asc_build_number.py`, `testflight_notes.py`, `testflight_beta.py` | upload with build number from App Store Connect; notes; send to beta |
| `kit/ios/pull_testflight_feedback.py`, `sort_feedback.py` | pull TestFlight feedback into git-ignored feedbacks/ |
| `templates/ios/` | `swift.yml` workflow (`swift ready` check), CLAUDE.md iOS section, new-testers text |
| `templates/core/` | `tests.yml` workflow, CLAUDE.md rules (caveman talk, short sessions, worktrees, merge gate), docs skeleton, kit.env.example |
| `templates/claude-user-settings.example.json` | `~/.claude/settings.json` autoMode soft_deny + environment pattern |

Not harvested yet (too tied to Aestro): qa.sh runner, check_layouts multi-phone screenshots, QA dashboard, test-selection and compile cache. Add when a second iOS app needs them.

Per-repo settings: `kit.env` (tracked). Secrets: `.env.local`, `CLAUDE.local.md` (git-ignored). Never commit secrets here.
