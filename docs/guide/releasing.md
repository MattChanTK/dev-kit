# Releasing dev-kit

dev-kit tests itself on **both Linux and macOS** (GitHub-hosted, free for a public repo) because projects run the kit on Macs: BSD tools and bash 3.2 behave differently from GNU and bash 5. A tag is only made after both pass.

```mermaid
sequenceDiagram
    participant C as Contributor
    participant PR as Pull request
    participant CI as dev-kit CI (test.yml)
    participant R as release job
    C->>PR: change + kit/VERSION bump + "## vX.Y.Z" at top of CHANGELOG.md
    PR->>CI: tests (ubuntu-latest) and tests (macos-latest)
    CI-->>PR: both green
    PR->>CI: merge to main (push)
    CI->>CI: tests on Linux + macOS again
    CI->>R: only if both pass
    R->>R: kit/VERSION tag missing? create tag + GitHub release<br/>with that CHANGELOG section
```

- Semver: patch = fix; minor = new tool or option; major = a change a project must act on (renamed setting, moved file).
- No bump in the PR = no release (fine for docs-only changes).
- Manual fallback (e.g. the macOS runner stalled after a green PR): Actions > release > Run workflow. It does the same "tag if `kit/VERSION` is new" step.
- Projects pick the tag up on their own schedule with `kit.sh update`.

## Common macOS traps
The macOS job catches these: `wc -l` pads its output with spaces (compare as numbers, not text; `lint_repo.py` flags this), empty-array expansion under `set -u` in bash 3.2 (use `"${a[@]+"${a[@]}"}"`; `lint_repo.py` flags this), `/var` vs `/private/var` temp paths, BSD `sed -i` needing an argument.

---
[Guide index](README.md)
