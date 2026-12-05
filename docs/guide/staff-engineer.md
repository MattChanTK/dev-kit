# Staff Engineer (optional)

A working template for work that spans several agent sessions: one **lead** session (the Staff Engineer) gets written authority from the owner to approve plans, push and PR opening, and to review code. Feature sessions follow it. The owner keeps merges, paid actions, their own accounts and keys, and production.

The playbook ships in every project at [`kit/roles/staff-engineer.md`](../../kit/roles/staff-engineer.md), so agents can read it there. The core `AGENTS.md` template has a short "Staff Engineer (optional)" section that names the term and points at the playbook.

```mermaid
flowchart LR
  O[Owner] -- names lead, hard rules, merges --> L[Staff Engineer]
  L -- approve plan / push / PR, review --> F1[Feature session]
  L --> F2[Feature session]
  F1 -- plan, diff --> L
  F2 -- plan, diff --> L
  L -- merge summary, device-only steps --> O
```

## When to use it
- A release or feature that needs several sessions or PRs at once.
- The owner is often away and doesn't want to approve each plan, push and PR.

Not worth it for one session on one ticket: the AGENTS.md rules alone are enough.

## Why it stays optional and agent-neutral
- Off until the owner names a lead in words. The file being in `kit/` grants nothing.
- The "owner only" list (merges, paid actions, accounts and keys, production) is fixed; a project can narrow the delegation, not widen it past the AGENTS.md merge gate.
- Plain roles (owner, lead, feature session) and plain markdown: Claude Code, Codex, Gemini CLI, Cursor and Antigravity can all follow it. Handoff notes go wherever the next lead can read them.

## Upgrading a project
`kit.sh update` brings the playbook but never edits `AGENTS.md`. To get the section, copy it from `templates/core/AGENTS.md` (it sits before `## QA`).
