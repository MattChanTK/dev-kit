# dev-kit guide

How dev-kit works, for people who use it in a project and people who change it. The [README](../../README.md) is the short reference (one table of every tool); these pages explain how the parts fit together.

Marks used below:
- 🍎 needs a Mac (macOS host, sometimes Xcode). Everything unmarked runs on macOS or Linux.
- 📱 iOS add-on only (`kit/ios/`, installed with `--ios`). A project without `kit/ios/` can skip these parts.

Each page stands alone, so you can read only the one you need.

## Pages
| Page | For |
|---|---|
| [What dev-kit is, core and iOS add-on](#what-dev-kit-is) | everyone, start here |
| [Install, update, contribute; settings and secrets](install.md) | setting up a project, upgrading the kit |
| [A session's flow](workflow.md) | worktrees, check, commit, push, PR, merge |
| [Lanes](lanes.md) | `lane.sh`: heavy, light, quick ⚡ slots on one machine |
| [QA and the dashboard](qa.md) | `qa.sh`, `qa_dashboard.py`, `check.sh` |
| [CI](ci.md) | workflow templates, where jobs run, self-hosted Mac runner 🍎, Swift gate 📱 |
| [Releasing dev-kit](releasing.md) | tags, Linux + macOS CI, semver |
| [Daily maintenance bot](daily-bot.md) | scheduled agent runs |
| [Staff Engineer (optional)](staff-engineer.md) | one lead agent session reviews and approves for the owner |
| [Troubleshooting](troubleshooting.md) | common failures and fixes |
| [Future work and contributing](contributing.md) | Linux runner, rules for kit changes |

## What dev-kit is

dev-kit is shared tooling, rules and a doc layout for small repos worked on by people and coding agents together. It gives each project the same answers to the same questions: how to commit safely, how parallel sessions avoid stepping on each other, how to run QA, how CI is set up, and how docs are laid out.

It is **vendored, not installed as a package**. Each project keeps a copy of the kit in its own `kit/` folder, pinned to a release tag written in `kit/VERSION`. A new dev-kit release changes nothing in a project until that project chooses to update.

```mermaid
flowchart LR
    subgraph DK["dev-kit repo"]
        main["main branch"] -->|"merge with new kit/VERSION"| tags["release tags<br/>v0.7.4, v0.7.5, ..."]
    end
    tags -->|"install.sh or kit.sh update"| A["project A<br/>kit/ at v0.7.5"]
    tags -->|"kit.sh update"| B["project B<br/>kit/ at v0.7.2"]
    tags -->|"install.sh --ios"| C["iOS project<br/>kit/ + kit/ios/ at v0.7.5"]
    A -.->|"kit.sh contribute"| main
```

What a project gets:
- `kit/tools/`: scripts (commit, push, secret scan, worktrees, lanes, QA, dashboard, lint, branch protection, ...).
- Starter files copied once from `templates/`: `AGENTS.md` rules for every agent (`CLAUDE.md` a symlink to it, `.gemini/settings.json` for Gemini CLI), `kit.env`, a `docs/` skeleton (CHANGELOG, BACKLOG, ARCHIVE, FEEDBACK, GLOSSARY, CODE_OVERVIEW, TESTING), a `tests.yml` CI workflow.

Starter files belong to the project after install: edit them freely. Only `kit/` is managed by the kit.


## Core and the iOS add-on

| | Core | iOS add-on 📱 |
|---|---|---|
| Folders | `kit/tools/`, `templates/core/` | `kit/ios/`, `templates/ios/` |
| Who gets it | every project | only `./install.sh <repo> --ios` |
| Runs on | macOS or Linux | 🍎 Mac with Xcode |
| Needs | bash, git, Python 3, `gh` | plus Xcode, simulators, App Store Connect key for uploads |

```mermaid
flowchart TB
    subgraph core["Core: macOS or Linux"]
        direction LR
        c1["commit.sh / push.sh<br/>scan_secrets.py"]
        c2["worktree.sh"]
        c3["lane.sh"]
        c4["check.sh / qa.sh"]
        c6["kit.sh"]
        c7["lint_repo.py<br/>protect_main.sh"]
    end
    subgraph ops["Ops add-on (--ops, or with --ios)"]
        o1["qa_dashboard.py<br/>dashboard_url.sh"]
        m1["setup_mac_runner.sh 🍎<br/>self-hosted runner"]
    end
    subgraph ios["iOS add-on 📱🍎"]
        direction LR
        i1["build.sh / xcodebuild.sh / simctl.sh"]
        i2["mac_pass.sh / swift_gate.sh"]
        i3["check_layouts.sh"]
        i4["testflight.sh and friends"]
    end
    ios -->|"uses lanes, lib.sh"| core
    ops -->|"reads lane state; runner runs CI that calls"| core
```

Rules of thumb:
- No `kit/ios/` in the project: ignore every iOS, Xcode, Swift, simulator, TestFlight and Mac-runner line anywhere in the kit's docs.
- Don't assume a Mac. Only the iOS add-on, the self-hosted Mac runner and a few dashboard extras (swap, simulators, LaunchAgent) need one.
- Adding the add-on later: copy `kit/ios/` and the `templates/ios/` files from dev-kit at the project's pinned tag. From then on `kit.sh update` keeps `kit/ios/` up to date.

