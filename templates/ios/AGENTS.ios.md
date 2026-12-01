
## iOS (kit/ios/)
- Device, team, bundle: `DEVICE`, `TEAM`, `BUNDLE` in git-ignored CLAUDE.local.md. The Xcode project keeps an empty `DEVELOPMENT_TEAM` and a placeholder bundle ID; tools pass the real ones on the command line.
- Call `kit/ios/xcodebuild.sh` and `kit/ios/simctl.sh`, never the raw binaries (they take the heavy lane).
- `kit/ios/ship.sh`: build, install, open on the iPhone (`--build` builds only). Ask first.
- Every Swift change: Debug and Release build on the same SHA before merge.
- **Merge gate:** open the PR (`swift ready` stays red). On a clean Mac checkout of the last commit run `kit/ios/mac_pass.sh` (tests + unsigned Debug build, pushes a git note for that tree; ask like a push). Then add the `run-swift-checks` label. GitHub skips its Mac job if the note exists, else runs it once. A later push needs the label re-added or a new mac pass. `skip-swift` only with {{OWNER}}'s yes. Require `tests` and `swift ready` on main.
- **TestFlight:** `kit/ios/testflight.sh` (type `yes`, or `--i-confirm-upload` for an approved run). Build number comes from App Store Connect. Never from the protected checkout. Ask first before upload, notes, or a beta submit.
- **What to Test:** write the user-visible changes in a text file, then `python3 kit/ios/testflight_notes.py build/whats-new.txt` (or pass a build number first). `python3 kit/ios/testflight_notes.py --lint build/whats-new.txt` prints the character count and PASS or FAIL, with no network. `docs/testflight_new_testers.txt` is added after the file every time, so you can leave the Getting started line in that footer. The composed text must have a "What's new in this beta" heading, at least one `- ` or `• ` bullet, and a "Getting started" line. Do not include `#12`, `PR 12`, ticket ids like `ABC-123`, or SHA-like hex tokens. Optional `KIT_WHAT_TO_TEST_FORBID` in kit.env is a comma list of extra forbidden words. `python3 kit/ios/testflight_beta.py` refuses to submit if the build's en-US What to Test is missing or fails that lint. It never withdraws a build.

  Example (the Getting started line may come from `docs/testflight_new_testers.txt` instead):

      What's new in this beta
      - A short tour appears the first time you open the camera (once after this update).
      - You can replay it from the menu under Help.

      Getting started: open the app, tap the shutter, and try the new tour.
- **Feedback:** `python3 kit/ios/pull_testflight_feedback.py` (read-only) files reports in git-ignored `feedbacks/`; triage into docs/FEEDBACK.md.
- **Layout check:** `kit/ios/check_layouts.sh --set alpha` (phones in KIT_LAYOUT_PHONES_ALPHA, shots in layout_shots.txt, rules in layout_rules.json, app side in LayoutDump.swift). Ask first. `--print-plan` is free.
