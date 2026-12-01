# Future work and contributing

**Wanted: Linux self-hosted runner.** `setup_mac_runner.sh` is macOS only (launchd service, osx-arm64 package). A Linux version would install the runner as a systemd service with the same private-repo guards (`register` refuses public repos, `audit`, `push.sh` check) and set the same kind of Actions variable, so the workflow templates could route jobs to it. Best built by someone who runs CI on their own Linux box: build it, test it there, open a PR.

```mermaid
flowchart LR
    now["today: setup_mac_runner.sh<br/>launchd, macOS"] --> next["wanted: Linux runner<br/>systemd, same guards"]
    next --> wf["templates route to it<br/>like KIT_MAC_RUNNER"]
```

**Contributing to dev-kit:**
1. Keep it generic: no project names, nothing tied to one language or platform in the core. iOS-only code goes in `kit/ios/`.
2. Each tool has a test next to it (`test_<tool>.sh` / `.py`); `check.sh` runs them. Add yours there.
3. Write for bash 3.2 and BSD tools as well as GNU; CI checks both.
4. In the PR: bump `kit/VERSION` and add a `## vX.Y.Z` CHANGELOG entry if projects should get it.
5. Update the README table (one line per tool) and the guide (docs/guide/) if the change alters how parts fit together.

---
[Guide index](README.md)
