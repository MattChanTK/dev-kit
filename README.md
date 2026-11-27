# dev-kit

Shared tooling, rules and doc layout for Matthew's repos (harvested from Aestro, 2026-11-27).

## How projects use it
Each project vendors `kit/` at a release tag (`kit/VERSION`). Upgrades happen only when that project runs `kit/tools/kit.sh update`, so a new release never disturbs a project by surprise.

- **Start a repo:** `git clone` dev-kit, `git checkout vX.Y.Z`, `./install.sh <repo>`. Adds `kit/`, plus `CLAUDE.md`, `kit.env`, `docs/` skeleton, `.gitignore`, `.claude/settings.json` where missing.
- **Upgrade:** in the project, `kit/tools/kit.sh status` then `kit/tools/kit.sh update [tag]`. Refuses when kit/ has unsent local edits.
- **Contribute:** fix in the project's kit/, then `kit/tools/kit.sh contribute <branch>` pushes a dev-kit branch based on the pinned tag. Open a PR here; after merge, tag a release.
- **Release:** merge to main, add a `## vX.Y.Z` entry at the top of CHANGELOG.md, tag `vX.Y.Z`. Semver: patch = fix, minor = new tool or option, major = a change a project must act on (renamed setting, moved file).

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
| `templates/core/` | CLAUDE.md rules (caveman talk, short sessions, worktrees, merge gate), docs skeleton, kit.env.example |
| `templates/claude-user-settings.example.json` | `~/.claude/settings.json` autoMode soft_deny + environment pattern |

Planned: `kit/ios/` (xcodebuild/simctl wrappers, ship to phone, Mac pass + `swift ready` gate workflow, TestFlight scripts, QA runner).

Per-repo settings: `kit.env` (tracked). Secrets: `.env.local`, `CLAUDE.local.md` (git-ignored). Never commit secrets here.
