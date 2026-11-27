# Changelog

## v0.3.4 (2026-11-27)
- `kit/ios/test_swift_gate.sh` runs copies of the gate (swift_gate.sh, mac_pass_check.sh, lib.sh) inside its throwaway repo. v0.3.3's fix was not enough: mac_pass_check.sh reads the repo it lives in, not the current folder, so the test still failed right after a Mac pass on the caller's tree.
- Upgrade: optional (test-only).

## v0.3.3 (2026-11-27)
- `kit/ios/test_swift_gate.sh` runs in a throwaway repo, so a real Mac pass note on the caller's HEAD no longer turns "run" into "skip" (it failed in Aestro).
- `kit/ios/swift_gate.sh`: the wait message names `KIT_MAC_PASS_CMD` (default `kit/ios/mac_pass.sh`), for projects that keep their own mac_pass.
- `kit/tools/qa_dashboard.py --install-launchagent` puts `KIT_DASHBOARD_TITLE` in the agent's environment; the agent never loaded kit.env, so the page said "QA".
- Upgrade: optional. Set `KIT_MAC_PASS_CMD` if your mac pass isn't `kit/ios/mac_pass.sh`; reinstall the dashboard LaunchAgent to get the title.

## v0.3.2 (2026-11-27)
- iOS add-on is opt-in for kit/ too: `install.sh` copies `kit/ios/` only with `--ios`; `kit.sh update` refreshes `kit/ios/` only in projects that have it, and a project without it has no "local edits". `kit.sh contribute` from such a project keeps dev-kit's `kit/ios/`. New `test_kit.sh`.
- Upgrade: non-iOS projects may `git rm -r kit/ios` after updating.

## v0.3.1 (2026-11-27)
- Core template: removed `docs/company/` (MINUTES.md, STRUCTURE.md) and the MINUTES line in CLAUDE.md. No longer needed.
- Upgrade (optional): `git rm -r docs/company` and drop the MINUTES line from your CLAUDE.md.

## v0.3.0 (2026-11-27)
- `kit/tools/qa.sh`: generic QA entry point (smoke, pr, batch, release NAME / NAME) driven by KIT_QA_* command lists in kit.env; every run takes a lane.sh slot (heavy 1, light 3) so sessions queue; logs to KIT_QA_LOG_DIR.
- `kit/tools/qa_dashboard.py` + `dashboard_url.sh`: QA dashboard from Aestro, project-neutral (KIT_DASHBOARD_TITLE; simulators only when Xcode is present). Config in ~/.config/kit-qa-dashboard, LaunchAgent com.kit.qa-dashboard.
- `kit/tools/layout_rules.py`: rules-file layout checker. iOS: `kit/ios/check_layouts.sh` simulator driver, `templates/ios/LayoutDump.swift`, `build.sh`, `release_check.sh`, `release_gate.py`.
- Lanes now live in $TMPDIR/kit-lanes, shared by every kit project on the machine.
- Removed stray test lines from v0.1.0 (lane.sh comment, bogus v0.1.1 changelog entry).
- Upgrade: optional. Add KIT_QA_* to kit.env to use qa.sh (see kit.env.example).

## v0.2.1 (2026-11-27)
- check.sh: kit self-tests run without the project's settings (all KIT_* plus whatever kit.env / .env.local exported, and KIT_NO_ENV=1). Fixes worktree test failing in projects with `KIT_MAIN_BRANCH=master`.
- Upgrade: nothing to do.

## v0.2.0 (2026-11-27)
- iOS add-on `kit/ios/`: xcodebuild/simctl wrappers, ship, Mac pass + swift gate + runner pick, TestFlight upload/notes/beta, feedback pull/sort. Settings in kit.env (KIT_XCODE_PROJECT, KIT_SCHEME, KIT_TEST_CMD, KIT_RUNNER_LABEL, KIT_APP_FILE_RE, KIT_UI_FILE_RE).
- `install.sh --ios` adds templates/ios (swift.yml, CLAUDE.md iOS section). Core template gains `tests.yml`.
- `release` workflow: merging a new kit/VERSION to main tags it and makes a GitHub release.
- lib.sh: `KIT_NO_ENV=1` skips loading kit.env/.env.local (tests).
- Upgrade: nothing to do for core-only repos.

## v0.1.0 (2026-11-27)
- First release, harvested from Aestro: commit/push with secret scan, scrub_report, worktree, lane, roll_changelog, check, kit.sh (status/update/contribute), install.sh, core templates, Claude user-settings example.
- AESTRO_* settings renamed KIT_*; per-repo values in kit.env.
