# Testing

Each suite: what it covers, when it runs, what it blocks. `kit/tools/check.sh` runs the fast ones (kit tests + `KIT_CHECKS` in kit.env). Optional `suites.conf` runs the `always` suites plus the owners of the changed folders instead of every `KIT_CHECKS` line.
Feature and fix PRs: add a test that fails if the change breaks (AGENTS.md, Merge gate).
