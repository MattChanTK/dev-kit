
## iOS (kit/ios/)
- Device, team, bundle: `DEVICE`, `TEAM`, `BUNDLE` in git-ignored CLAUDE.local.md. The Xcode project keeps an empty `DEVELOPMENT_TEAM` and a placeholder bundle ID; tools pass the real ones on the command line.
- Call `kit/ios/xcodebuild.sh` and `kit/ios/simctl.sh`, never the raw binaries (they take the heavy lane).
- `kit/ios/ship.sh`: build, install, open on the iPhone (`--build` builds only). Ask first.
- Every Swift change: Debug and Release build on the same SHA before merge.
- **Merge gate:** open the PR (`swift ready` stays red). On a clean Mac checkout of the last commit run `kit/ios/mac_pass.sh` (tests + unsigned Debug build, pushes a git note for that tree; ask like a push). Then add the `run-swift-checks` label. GitHub skips its Mac job if the note exists, else runs it once. A later push needs the label re-added or a new mac pass. `skip-swift` only with {{OWNER}}'s yes. Require `tests` and `swift ready` on main.
- **TestFlight:** `kit/ios/testflight.sh` (type `yes`, or `--i-confirm-upload` for an approved run). Build number comes from App Store Connect. Never from the protected checkout. Ask first before upload, notes, or a beta submit.
- **What to Test:** write whatever testers should read in a text file, then `python3 kit/ios/testflight_notes.py build/whats-new.txt` (or pass a build number first). `docs/testflight_new_testers.txt` is added after the file every time. `python3 kit/ios/testflight_beta.py` refuses to submit if the build's en-US What to Test is missing or blank. It never withdraws a build. Apple's 4000-character limit always applies. Each app decides what to send.

  Recommended template for the notes file (apps may write a different form). The Getting started line comes from `docs/testflight_new_testers.txt`, which is appended after the file; do not repeat it here:

      What's new in this beta
      - A short tour appears the first time you open the camera (once after this update).
      - You can replay it from the menu under Help.

  `python3 kit/ios/testflight_notes.py --lint build/whats-new.txt` prints the character count and whether the notes file matches that template, with no network. It exits nonzero only when `KIT_WHAT_TO_TEST_LINT=1` is set in `kit.ios.env` (optional). That setting enforces the template on the app's own notes (before the footer): a "What's new in this beta" heading and at least one `- ` or `• ` bullet, and forbids `#12`, `PR 12`, ticket ids like `ABC-123`, and SHA-like hex tokens. Optional `KIT_WHAT_TO_TEST_FORBID` is a comma list of extra forbidden words, used only when the lint is on. iOS settings live in `kit.ios.env` (a new `--ios` install copies commented defaults from `templates/ios/kit.ios.env`; the tools read it after `kit.env`, so a key set in both takes the `kit.ios.env` value).
- **Feedback:** `python3 kit/ios/pull_testflight_feedback.py` (read-only) files reports in git-ignored `feedbacks/`; triage into docs/FEEDBACK.md.
- **Layout check:** `kit/ios/check_layouts.sh --set alpha` (phones in KIT_LAYOUT_PHONES_ALPHA, shots in layout_shots.txt, rules in layout_rules.json, app side in LayoutDump.swift). Ask first. `--print-plan` is free.
