# Daily maintenance bot

A scheduled agent run (fresh session each day) can keep a kit repo healthy: update the kit tag, run `check.sh`, watch its own PRs, triage feedback, report in one line on a quiet day. Each project owns its own prompt; the kit only fixes the shared parts.

```mermaid
flowchart LR
    subgraph mac["Self-hosted runner 🍎 (optional)"]
        dd["daily-data.yml<br/>tools/daily_data.sh<br/>(keys stay local)"] --> art["scrubbed JSON<br/>'daily-digest' artifact"]
    end
    subgraph cloud["Scheduled cloud run"]
        st["state file:<br/>what was already checked"] --> run["kit.sh status / update<br/>check.sh<br/>own PRs only"]
        art -->|"gh api download"| run
        run --> rep["report: one line if quiet"]
    end
```

Full guide, lessons and setup steps: [docs/DAILY_BOT.md](../DAILY_BOT.md).

---
[Guide index](README.md)
