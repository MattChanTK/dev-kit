# {{PROJECT}}

{{One line: what this repo is, stack, platform.}}
Rules for every coding agent (Claude Code, Antigravity, Gemini CLI, Codex, Cursor…). Edit AGENTS.md only: `CLAUDE.md` is a symlink to it and `.gemini/settings.json` points Gemini CLI here (`kit/tools/agent_rules.sh --check`). No GEMINI.md: Antigravity would load it on top of this file.
Shared tooling: `kit/` = dev-kit at the tag in `kit/VERSION` (see Kit below). Settings the tools read: `kit.env` (plus `kit.ios.env` for the iOS add-on). Secrets: git-ignored `.env.local` and `CLAUDE.local.md`, never committed.
File map: docs/CODE_OVERVIEW.md and docs/code/ (keep updated when files change).
Words with a set meaning: docs/GLOSSARY.md. Read before naming things or writing copy; add a row when you coin a term.

## Talk short (caveman mode)
Applies to every coding agent and subagent (Claude, cloud agents, bots).
- Agent to agent (subagents, handoffs, briefs, reports, PR notes for bots): caveman mode. As short as possible. Facts, SHAs, file:line, asks. No filler.
- To {{OWNER}}: almost caveman, a bit more readable. Short plain sentences, key facts and asks only. No recaps.

## Keep sessions short (tokens)
Every call re-reads the whole conversation, so long sessions cost the most. Auto-compact at 200k (`.claude/settings.json`).
- One ticket or feature per session. New unrelated request: offer a fresh session.
- At a natural stop (commit, merge, finished ticket), check context; past ~150k, suggest a fresh session with a short brief.
- Code research: start with docs/CODE_OVERVIEW.md and docs/code/, then open only the lines you need. Doc disagrees with code: trust code, fix the doc.
- Read only the part of a file you need.

## One worktree per session
Several sessions run at once; each works apart.
- **Start:** before changing files, make a worktree on a new branch from main: `kit/tools/worktree.sh create <name>`. Read-only work needs none.
- **Setup:** `kit/tools/lib.sh` copies `CLAUDE.local.md` and `.env.local` (plus any file in `KIT_SECRET_ENV_FILES`) from the main checkout into a worktree. `kit/tools/scan_secrets.py` fails if `CLAUDE.local.md` is missing.
- **Finish:** `kit/tools/check.sh`, commit on the branch (`kit/tools/commit.sh`), push (ask first). Do not merge.
- **Clean up:** `kit/tools/worktree.sh prune` removes merged, clean worktrees. `remove <name>` refuses a dirty tree without `--force`.
- **Conflicts:** in CHANGELOG and other newest-first docs, keep both entries. Unclear code conflict or someone else's uncommitted work: stop and ask; never discard it.
- Tests, QA and uploads refuse to run in the protected checkout (`KIT_PROTECTED_CHECKOUT`).

## Merge gate
No merge to main, no deploy, no release upload, without {{OWNER}}'s yes. Docs-only changes may go straight to main.
When {{OWNER}} says "merge" on a PR, that is the yes: wait for the required checks to go green, then merge without asking again. If a check fails, fix it or report it; don't merge red.
Never merge with required checks red or missing. {{List required checks, e.g. `tests`.}}
Ask first: push, deploy, anything that calls a paid API, anything that changes live data.
Feature and fix PRs: add a test that fails if the change breaks. Strongly recommended, not a gate. Skip when overkill (tiny, docs, tooling, hard-to-test UI) and say why in the PR.
Optional `suites.conf` (repo root, see `suites.conf.example`): each suite owns folders (`owns`, `uses`, `ignore`, `always`; no patterns), and `check.sh` runs the `always` suites plus the owners of the changed files. No file: every `KIT_CHECKS` line, as before. Push to main, a `v*` tag, a manual run, or a changed file nothing owns runs every suite. `kit/tools/ci_suites.sh why <file>` explains a pick.

## Staff Engineer (optional)
"Staff Engineer" = a lead session {{OWNER}} names to run work across several sessions or PRs. It approves plans, push and PR opening, and reviews code; other sessions follow its directions. {{OWNER}} keeps merges, paid actions, their own accounts and keys, and production. Off until {{OWNER}} names one. When work spans several sessions or PRs, offer it once. Playbook: `kit/roles/staff-engineer.md`.

## QA
`kit/tools/qa.sh` is the single QA entry point: `smoke` (dev, dirty OK), `pr N` (one PR in a temp worktree), `batch N…` (stack PRs, layout check if UI changed), `release NAME` (GO or NO-GO). Commands come from kit.env (KIT_QA_*). `--print-plan` shows the steps. It never merges, pushes to main, uploads or calls paid APIs.
Every heavy or light run takes a `kit/tools/lane.sh` slot, so parallel sessions queue instead of overloading the machine. Logs go to ~/qa-logs. With the ops add-on (`kit/ops/` present), the QA dashboard (`kit/ops/qa_dashboard.py`, `kit/ops/dashboard_url.sh`) shows lanes, logs and open PRs; never paste or log its token.
A layout-check failure (missing dump, timeout) is real: bring it to {{OWNER}}, don't rerun.

## Docs (keep them in this shape)
- `README.md`: what it does, install, setup. Update when a feature changes.
- `docs/CHANGELOG.md`: newest first; date, what was built, decisions, lessons, commit hashes. Add an entry with each change. Over 80 KB: `python3 kit/tools/roll_changelog.py` (check.sh fails until you do). Read only the top or grep.
- `docs/BACKLOG.md`: unbuilt work in priority order: a table (code, item, owner, impact, effort), each row linking `docs/backlog/<KIND>/<CODE>.md`. Code = kind + next number, never reused (e.g. APP-007). Done or dropped: delete file and row, add a row to ARCHIVE, name the code in CHANGELOG. No changelog entry for just filing a ticket.
- `docs/ARCHIVE.md`: finished and dropped items, newest first.
- `docs/FEEDBACK.md`: reported problems, newest first, FB code, resolving ticket, state. Triage first; suggest, don't fix unasked.
- `docs/GLOSSARY.md`, `docs/CODE_OVERVIEW.md`, `docs/code/`, `docs/TESTING.md`.

## Shortcuts
- `kit/tools/check.sh`: every fast test (`KIT_CHECKS`, or `suites.conf` suites when that file exists; plus kit self-tests when kit/ changed). Runs freely.
- `kit/tools/commit.sh "message" file…`: stages only the named files, secret-scans, commits. Adds a trailer only when `KIT_ATTRIBUTION` is set (opt-in).
- `kit/tools/push.sh`: lists outgoing commits, scans, pushes. Ask first.
- `kit/tools/worktree.sh create|list|remove|prune`.
- `kit/tools/lane.sh heavy|light -- cmd`: run-queue slot so parallel sessions don't overload the machine (heavy 1, light 3).
- `python3 kit/tools/scrub_report.py`: scrub logs before sharing. Never print keys, tokens, device IDs, team IDs, or emails.

## Secrets
Never print or commit keys. Never copy `.env.local`, `CLAUDE.local.md`, or key files (*.p8, *.pem) anywhere tracked.

## Kit (shared dev-kit, versioned)
`kit/` is a copy of github.com/MattChanTK/dev-kit at the tag in `kit/VERSION`. Other projects use it too.
- Don't change kit/ for this repo only. Repo-specific tools go in `tools/`.
- A kit fix that helps every project: edit kit/, test, then `kit/tools/kit.sh contribute <branch>` (pushes a dev-kit branch; ask first) and open a PR on dev-kit. Keep the edit here until a new tag ships it.
- Upgrade on purpose: `kit/tools/kit.sh status`, then `kit/tools/kit.sh update vX.Y.Z`, run `kit/tools/check.sh`, commit kit/ alone.
