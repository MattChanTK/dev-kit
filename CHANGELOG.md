# Changelog

## v0.2.2 (2026-11-27)
- Core template: dropped `docs/company/`. `MINUTES.md` and `STRUCTURE.md` now sit in `docs/`; CLAUDE.md template points at `docs/MINUTES.md`.
- Upgrade (optional): `git mv docs/company/* docs/ && rmdir docs/company`, then fix the MINUTES path in your CLAUDE.md.

## v0.1.1 (2026-11-27)
- lane fix

## v0.2.0 (2026-11-27)
- iOS add-on `kit/ios/`: xcodebuild/simctl wrappers, ship, Mac pass + swift gate + runner pick, TestFlight upload/notes/beta, feedback pull/sort. Settings in kit.env (KIT_XCODE_PROJECT, KIT_SCHEME, KIT_TEST_CMD, KIT_RUNNER_LABEL, KIT_APP_FILE_RE, KIT_UI_FILE_RE).
- `install.sh --ios` adds templates/ios (swift.yml, CLAUDE.md iOS section). Core template gains `tests.yml`.
- `release` workflow: merging a new kit/VERSION to main tags it and makes a GitHub release.
- lib.sh: `KIT_NO_ENV=1` skips loading kit.env/.env.local (tests).
- Upgrade: nothing to do for core-only repos.

## v0.1.0 (2026-11-27)
- First release, harvested from Aestro: commit/push with secret scan, scrub_report, worktree, lane, roll_changelog, check, kit.sh (status/update/contribute), install.sh, core templates, Claude user-settings example.
- AESTRO_* settings renamed KIT_*; per-repo values in kit.env.
