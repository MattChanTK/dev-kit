# A session's flow

Several sessions (people or agents) often work on one repo at once. The kit keeps them apart with one worktree per session, and it keeps the everyday checkout clean: tests, QA and uploads refuse to run in `KIT_PROTECTED_CHECKOUT`.

```mermaid
flowchart LR
    start(["new task"]) --> wt["worktree.sh create name<br/>(new branch from main)"]
    wt --> edit["edit code + docs"]
    edit --> chk["check.sh<br/>(KIT_CHECKS, + kit tests if kit/ changed)"]
    chk -->|"red"| edit
    chk -->|"green"| cm["commit.sh 'msg' files<br/>(named files only, secret scan)"]
    cm --> push["push.sh<br/>(list commits, scan, push)"]
    push --> pr["pull request"]
    pr --> ci["CI: tests<br/>(+ swift ready 📱)"]
    ci -->|"green + owner's yes"| merge["merge"]
    merge --> prune["worktree.sh prune<br/>(removes merged, clean trees)"]
```

- `worktree.sh create <name>`: one hidden root (`KIT_WORKTREE_ROOT`, default `~/Projects/.kit-worktrees`). Reuses an existing tree of that name.
- `worktree.sh prune`: removes a worktree only when its branch is merged (squash merges included) and the tree is clean. `remove <name>` refuses a dirty tree without `--force`.
- `commit.sh` stages only the files you name, so another session's half-done work is never swept into your commit. No Co-authored-by trailer unless `KIT_ATTRIBUTION` is set in kit.env or the environment, or you pass `--co-author "Name <email>"`. The old default was `Co-Authored-By: Claude <noreply@anthropic.com>`. Put that string in `KIT_ATTRIBUTION` to opt back in.
- `push.sh` refuses to push from a checkout whose repo has a self-hosted runner on this machine and is not private (see [CI](ci.md#self-hosted-mac-runner-optional--private-repos-only)).
- `protect_main.sh` (dry run by default, `--apply` to write) sets a branch ruleset on main: no deletion, no force-push, required checks from `KIT_REQUIRED_CHECKS`. A private repo on a free plan can't enforce rulesets; the tool says so.

---
[Guide index](README.md)
