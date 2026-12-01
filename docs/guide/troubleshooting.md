# Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `scan_secrets.py` fails: CLAUDE.local.md missing | CI or cloud session: `touch CLAUDE.local.md` first (it is git-ignored). |
| "refusing to run in the protected checkout" | You're in `KIT_PROTECTED_CHECKOUT`. `kit/tools/worktree.sh create <name>` and work there. |
| `kit.sh update` refuses: local edits | Send them with `kit.sh contribute <branch>`, or `--force` to drop them. |
| A run sits "waiting" | Another run holds the lane. See who on the dashboard. Slots free themselves when a process dies. |
| Quick run exits 124 | It went over the 30 s cap. Use the light lane for that job. |
| CI job pending forever | Self-hosted Mac asleep or offline; it runs on waking. Or add `ci-on-github` to run on GitHub-hosted. |
| `lint_repo.py workflows` fails | A self-hosted `run:` step isn't wrapped in `kit/tools/lane.sh`. |
| `protect_main.sh` says HTTP 403 | The plan doesn't enforce rulesets on private repos. Check the required checks on each PR yourself. |
| 📱 `swift ready` red after a push | New tree has no pass. Run `mac_pass.sh` on a clean checkout, or re-add `run-swift-checks`. |
| Test passes on Linux, fails on macOS | BSD tool or bash 3.2 difference; see [macOS traps](releasing.md#common-macos-traps). |

---
[Guide index](README.md)
