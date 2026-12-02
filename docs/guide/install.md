# Install, update, contribute

## Install (once per repo)
```bash
git clone https://github.com/MattChanTK/dev-kit && cd dev-kit
git checkout vX.Y.Z                 # always a release tag
./install.sh ../my-repo             # core only
./install.sh ../my-repo --ops       # core + ops add-on (QA dashboard)
./install.sh ../my-repo --ios       # core + ops + iOS add-on 📱
```
`install.sh` copies `kit/`, writes the tag to `kit/VERSION`, and adds starter files only where missing (it never overwrites). It commits nothing. It puts the agent rules in `AGENTS.md` (moving an existing `CLAUDE.md` there) and makes `CLAUDE.md` a symlink to it, so every agent reads one copy. Then fill the `{{...}}` placeholders in `AGENTS.md` and `kit.env`, run `kit/tools/check.sh`, and commit.

## Update (when the project chooses)
```bash
kit/tools/kit.sh status             # pinned tag, latest tag, local edits to kit/
kit/tools/kit.sh update v0.7.5      # or no tag = latest
kit/tools/check.sh
# commit kit/ on its own
```
`update` prints the CHANGELOG entries between the two tags. It refuses if `kit/` has local edits (contribute them first, or `--force` to drop them). It keeps `kit/ios/` and `kit/ops/` only where they already exist (`kit/ops/` is also added to kits from before v1.1.0); `--no-ops` leaves ops out.

## Contribute (a kit fix found in a project)
Fix it in the project's `kit/`, test it there, then:
```bash
kit/tools/kit.sh contribute my-fix  # pushes a dev-kit branch based on the pinned tag
```
Open a PR on dev-kit from that branch. Keep the edit in the project until a new tag ships it, then `kit.sh update` to that tag (the local edit disappears because it is now upstream).

```mermaid
sequenceDiagram
    participant P as Project repo
    participant K as dev-kit
    P->>K: kit.sh status (compare kit/ with pinned tag)
    K-->>P: latest tag, local edits
    alt local edits exist
        P->>K: kit.sh contribute branch (secret scan, push)
        Note over K: PR, review, merge, tag
    end
    P->>K: kit.sh update vX.Y.Z
    K-->>P: new kit/, changelog since old tag
    Note over P: check.sh, commit kit/ alone
```

Don't change `kit/` for one project's needs. Project-specific tools go in the project's own `tools/`.


## Settings and secrets

| File | Tracked? | Holds |
|---|---|---|
| `kit.env` | yes | core settings the kit reads (`KIT_*`): checks to run, QA commands, protected checkout, worktree root, required checks, lint options |
| `kit.ios.env` | yes | iOS add-on settings (project and scheme, Swift gate, Mac pass hooks, layout check, What to Test lint). `install.sh --ios` copies it from `templates/ios/kit.ios.env` if missing. Read after `kit.env`, only when `kit/ios/` is installed |
| `.env.local` | no (git-ignored) | secrets and keys (list more env files, e.g. `.env`, in `KIT_SECRET_ENV_FILES`) |
| `CLAUDE.local.md` | no (git-ignored) | private machine facts (device, team, bundle IDs) |

`kit/tools/scan_secrets.py` reads the values in `.env.local` (or every file in `KIT_SECRET_ENV_FILES`) and `CLAUDE.local.md` and blocks any commit or push that contains them, plus common key shapes and the git email. It fails if `CLAUDE.local.md` is missing (in CI or a cloud session, `touch CLAUDE.local.md` first). `commit.sh`, `push.sh` and `kit.sh contribute` all run it.

`kit/tools/scrub_report.py` removes keys, tokens, emails and device IDs from logs before you share them.

Starting values with comments: `templates/core/kit.env.example` (core) and `templates/ios/kit.ios.env` (iOS add-on). `KIT_ATTRIBUTION` is commented out there: commits have no Co-authored-by trailer until you set it, or pass `commit.sh --co-author "Name <email>"`.

Load order for the kit's tools: `kit.env`, then `kit.<addon>.env` for each installed add-on (`kit/<addon>/` exists; only `ios` so far), then `.env.local`. Values already in the process environment win for Python tools. A key set in both `kit.env` and `kit.ios.env` takes the value in `kit.ios.env`, so an uncommented line there overrides `kit.env`. An app that already has iOS keys in `kit.env` keeps working unchanged; move them when you like. `kit.sh update` never touches these files, so an app that was set up before `kit.ios.env` existed copies `templates/ios/kit.ios.env` once if it wants the commented defaults. Future add-ons follow the same name, `kit.<addon>.env`.

---
[Guide index](README.md)
