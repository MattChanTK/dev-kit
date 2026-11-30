# Plan: CI template, feedback mail helper, QA/lib compile cache, TestFlight ad hoc template

Docs only. For another agent to implement later. Do not implement in this PR. Do not merge this plan, or any follow-up PR it describes, without the owner's yes. This repository is public: no project names, private paths, runner labels, bundle IDs, emails, or secrets in any file this work adds.

Companion to v0.6.0 (`protect_main`, `lint_ops`, TestFlight `--wait-for-review-slot`, layout/guard tests). That release is a separate PR. This plan does not depend on landing those tools first, except the "remove local copies" section, which starts after a project has bumped kit to the tag that already has the copy.

## Standing gates (every item)

- Work in a worktree under the owner's QA clones directory, not the everyday checkout. Remove the worktree when the job is done.
- Run the new or changed tests on the Mac. Do not start GitHub Actions jobs until hosted minutes are back (about 2026-12-04).
- `kit/tools/check.sh` must pass on the Mac before a kit PR is opened.
- Grep the diff for project names, `~/Projects`, personal emails, tokens, key files, and App Store Connect identifiers. Zero hits.
- Code changes go through a PR. The owner says yes before any merge, any TestFlight or App Store Connect upload, any ruleset `--apply`, and any deletion of a project file that is not a straight copy of a kit tool already bumped in that project.
- Never withdraw or cancel another TestFlight build. Never call paid APIs. Never print secrets.
- iOS-only tools live under `kit/ios/` (or `templates/ios/`). Core tools live under `kit/tools/` (or `templates/core/`).
- Keep current defaults. New behaviour is opt-in or behind a copy of a template, not a surprise change to existing callers.

## Order

1. After v0.6.0 is tagged and a project has run `kit/tools/kit.sh update` to that tag: remove that project's local copies of the v0.6.0 tools (section below). Own PR in the project. Can start before items 5–8.
2. Item 6 (feedback helper) and the kit half of item 7 (compile cache in lib) can be done on the Mac now; they do not need Actions minutes.
3. Item 5 waits until Actions minutes are back (about 2026-12-04). Do not flip a project onto `tests.yml` just to watch it fail for lack of minutes.
4. Item 8 is a template plus tests that do not dispatch a live upload. Never start the workflow as part of landing the template.
5. Prefer one kit PR per item (or 6+7 together if the diff stays small). Project follow-up PRs are separate and come after the kit tag they need.

## Remove local copies after a kit bump

### Goal

Once a project vendors a kit tag that already contains a tool, delete the project's duplicate and call the kit path, so the two cannot drift.

### Exact files (after v0.6.0, in the project, not in this repo)

Delete only when that project's `kit/VERSION` is at v0.6.0 or later and a Mac QA run has used the kit copy:

- `tools/lint_ops.py`, `tools/test_lint_ops.py` → `kit/tools/lint_ops.py`, `kit/tools/test_lint_ops.py`. Point `KIT_CHECKS` (or the project's test entry) at the kit test. Set `KIT_LINT_SHELL_DIRS`, `KIT_LINT_HEAVY_ALLOW`, `KIT_LINT_CHANGELOG`, `KIT_LINT_CHANGELOG_POINTER` in `kit.env` if the project needs more than the defaults.
- `tools/test_testflight_guard.sh` → `kit/ios/test_testflight_guard.sh`.
- Do not delete a project `tools/check_layouts.sh` that still owns product-specific shot choreography. The kit driver is `kit/ios/check_layouts.sh`. Do not paste product choreography into the kit.
- Do not delete a project layout-order test that exercises a session protocol the kit does not use. Kit handshake stays dump-token (`LayoutDump.swift`).
- `kit/tools/protect_main.sh` is new in v0.6.0. Dry-run in the project, show the owner the plan, apply only after the owner's yes. A 403 means this plan does not enforce rulesets (private repositories need a paid plan).

After later tags from items 5–8, delete the matching local copies listed in each item's "project follow-up".

### Steps

1. `kit/tools/kit.sh update <tag>` in a project worktree.
2. Run the kit tests and the project's suites that used to call the local copy.
3. Delete the local files, update callers and `KIT_CHECKS`.
4. Open a project PR. Mac QA. Owner yes to merge.

### Pass / fail

Pass: `kit/tools/check.sh` and the project suites pass; `git grep` for the deleted paths only finds changelog notes and this plan; no leftover wrappers that still import `tools/lint_ops.py`. Fail: a test still points at a deleted path, or lint/changelog rules silently get weaker (pointer dropped, allowlist widened without a reason).

### Risks

A project changelog rule (required pointer file, extra heading shape) must be expressed with `KIT_LINT_*`, not dropped. A project `tools/lib.sh` that does not source the kit lib is item 7, not a v0.6.0 copy-delete.

---

## Item 5 — Project CI onto the kit `tests.yml` template

### Goal

A project that still uses a custom `ci.yml` plus a wrapper script (`tools/ci_linux_tests.sh`: server tests, site tests, Python tests, `python3 kit/tools/scan_secrets.py --all`, light lane) should use `templates/core/.github/workflows/tests.yml` the same way the other kit iOS project already does: job name `tests`, `scan_secrets.py --all`, then `touch CLAUDE.local.md && kit/tools/check.sh`. Required-check name stays `tests`. Do this only after hosted Actions minutes are back (about 2026-12-04). Until then, keep running those suites on the Mac.

### Exact files

Kit (only if the template is missing something the wrapper needs):

- `templates/core/.github/workflows/tests.yml` (already: PR/push to `main`, `labeled` for `ci-on-github`, runner expression via `KIT_MAC_RUNNER`, `GIT_AUTHOR_*` / `GIT_COMMITTER_*` instead of `git config --global`, `scan_secrets.py --all`, `check.sh`)

Project (private repo PR, after minutes are back):

- `.github/workflows/tests.yml` (copy the template; keep the job id/name `tests`)
- `.github/workflows/ci.yml` (remove once `tests.yml` is required and green)
- `tools/ci_linux_tests.sh` (either delete after its commands live in `KIT_CHECKS`, or keep it as one `KIT_CHECKS` line)
- `kit.env` (`KIT_CHECKS` must include whatever the wrapper ran that `check.sh` does not: typically `server/test.sh`, `site/test.sh`, `tools/test_py.sh`. The workflow already runs `scan_secrets.py --all`; do not drop that.)
- `docs/TESTING.md` (point at `tests.yml` / `check.sh`, not `ci.yml`)

### Steps

1. Confirm hosted minutes are back. If not, stop.
2. On the Mac, in a project worktree, add the wrapper's commands to `KIT_CHECKS` (or one line that calls the existing wrapper). Run `kit/tools/check.sh` and confirm server, site, Python, kit self-tests, and the secret scan still run.
3. Copy `templates/core/.github/workflows/tests.yml` to `.github/workflows/tests.yml`. Do not put a runner label or repo name in the file; the template already uses `vars.KIT_MAC_RUNNER`.
4. Keep `persist-credentials: false` if the project needs it; add it to the kit template only if that is still correct for every kit user (default checkout credentials should stay least-privilege; if you change the template, say why in the kit CHANGELOG).
5. Open the project PR. After minutes are back, let `tests` run once. Do not also leave `ci.yml` as a required check.
6. When `tests` is green and the owner has said yes, merge, then delete `ci.yml` (same or follow-up PR). Update the branch ruleset only if the required check name would change (it should not).
7. Change the kit template only if a generic gap was found (for example a missing `permissions:` block). No project names in that change.

### Pass / fail

Pass: on the Mac, `check.sh` runs every suite the old wrapper ran; after minutes are back, the GitHub check named `tests` is green on the PR; `ci.yml` is gone; the ruleset still requires `tests` (and `swift ready` if it already did). Fail: a required check is missing or renamed; server/site/Python suites disappear from CI; a workflow file names a runner, a project, or a secret; jobs are started before minutes are back.

### Risks

Path filters were left off on purpose (a skipped job cannot be a required check). Do not add them. The old wrapper took a light lane; `check.sh` on a self-hosted Mac must not deadlock with another lane holder. Timeout: the template is 10 minutes; the old job was 15. Raise the project's copy if the suites need it, rather than surprising every kit user. `fetch-depth: 0` is in the template; keep it if `check.sh` or a project test needs history.

---

## Item 6 — `new_feedback.py` into `kit/ios/`

### Goal

Move the small helper that lists TestFlight feedback not yet included in a report, and marks IDs as reported, into the kit next to `pull_testflight_feedback.py` and `sort_feedback.py`. Default output stays a JSON list with no tester emails or names.

### Exact files

Kit:

- `kit/ios/new_feedback.py` (from the project's `tools/new_feedback.py`)
- `kit/ios/test_new_feedback.py` (from `tools/test_new_feedback.py`; temp folder, no network, no real feedback)
- `kit/tools/check.sh` (already runs `kit/ios/test_*.py`)
- `kit/ios/` existing `sort_feedback.py` (import path becomes a sibling; do not vendor a second copy)
- `README.md`, `CHANGELOG.md`, `kit/VERSION` (minor bump if this is its own release)

Project follow-up, after the tag:

- Delete `tools/new_feedback.py`, `tools/test_new_feedback.py`
- Point the mail job or docs (`docs/FEEDBACK.md` if present) at `python3 kit/ios/new_feedback.py` and `--mark-reported`

### Steps

1. Copy the scripts into `kit/ios/`. Keep the CLI: no args → JSON of new reports (oldest first; fields: `id`, `when`, `folder`, `screenshots`, `comment`, `cfBundleVersion`, `deviceModel`, `osVersion`, `locale`); `--mark-reported ID…` appends those IDs to `feedbacks/.reported`.
2. Read `feedbacks/*/*/feedback.json` as filed by `kit/ios/pull_testflight_feedback.py`. Import `sort_feedback` from the same directory. Folder default stays `<repo>/feedbacks`.
3. Never print or include tester email or name. Tests may use a fake `tester@example.com` in the fixture and must assert it does not appear in the JSON.
4. Times stay in the phone's zone (existing `sort_feedback.feedback_time` behaviour).
5. Strip project names, private paths, and product docs references. A generic comment may point at `docs/FEEDBACK.md` as an example, or say nothing.
6. Run `python3 -I kit/ios/test_new_feedback.py` and `kit/tools/check.sh` on the Mac.
7. Open a kit PR. After the tag and a project bump, delete the local copies in a project PR.

### Pass / fail

Pass: kit tests pass; JSON has no email/name keys or values; `--mark-reported` is idempotent enough that a second list call omits those IDs; unmarked reports stay listed, oldest first; grep of the kit diff has no project names. Fail: a tester email leaks; import breaks because `sort_feedback` is still imported from `tools/`; project tests still call `tools/new_feedback.py` after the delete PR.

### Risks

`feedbacks/.reported` is git-ignored; do not add it. Do not fetch from App Store Connect here (pull stays in `pull_testflight_feedback.py`). Do not change the JSON shape without a changelog note; a mail script may parse it.

---

## Item 7 — Project leftover QA/lib onto kit QA and `lib.sh`, plus `compile_swift` cache

### Goal

One iOS project still has a full local `tools/qa.sh` (~580 lines, hardcoded project commands, sources `tools/lib.sh`) and a `tools/lib.sh` that does not source `kit/tools/lib.sh`. It reimplements env loading, `need_lane`, `load_device`, and `compile_swift`, and it lists product Swift files. The other iOS project already sources the kit lib and uses `kit/tools/qa.sh`.

Lift only the generic `compile_swift` input-hash cache into the kit. Then switch the leftover project to `kit/tools/qa.sh` + a thin `tools/lib.sh` (source the kit lib, keep the product file list). Do not put product file lists, product layout choreography, or product smoke exceptions into the kit.

### Exact files

Kit:

- `kit/tools/lib.sh` (add generic `compile_swift`: `xcrun swiftc`, macOS SDK, `arm64-apple-macos14`, errors to `$output.log`, `COMPILE FAILED`, optional skip when a hash file next to the binary matches)
- `kit/tools/test_cache.sh` or the same cache helpers in `lib.sh` if they stay small: `compile_key` (compiler version, flags, input paths and contents). Unsigned Debug/Release *tree stamps* already exist in kit iOS build/pass tools — do not fork a second stamp format. Only lift stamp helpers that are still unique and generic; otherwise leave them in the project until compared.
- `kit/tools/test_lib.sh` or an extension of `kit/tools/test_kit.sh` / a new `kit/tools/test_compile_swift.sh`: fake or tiny Swift file, first compile writes the binary + hash, second compile prints `compile skipped (inputs unchanged)`, a content change rebuilds. Skip the compile itself on Linux if `xcrun swiftc` is missing, but still test `compile_key` hashing.
- `kit/tools/check.sh` (wire the new test)
- `README.md`, `CHANGELOG.md`, `templates/core/kit.env.example` if any new `KIT_*` is needed (prefer zero new settings)
- `kit/VERSION` (minor bump)

Project follow-up (leftover QA project):

- `tools/lib.sh` → source `kit/tools/lib.sh`, keep only the product `LOGIC_FILES` array (and a wrapper if `compile_swift` must pass extra flags). Delete reimplemented `need_lane`, env loading, and attribution if the kit already provides them.
- `kit.env` → add `KIT_QA_SMOKE`, `KIT_QA_FULL`, `KIT_QA_SELECT`, `KIT_QA_BUILDS`, `KIT_QA_LAYOUT`, `KIT_QA_AFTER_PASS`, `KIT_QA_RELEASE_ALPHA` / `KIT_QA_RELEASE_BETA` so `kit/tools/qa.sh` `--print-plan` matches the old `tools/qa.sh` plan (smoke, pr, batch, alpha/beta). Layout should keep calling the *project* `tools/check_layouts.sh` if that script is still the product choreography. Mac pass stays `KIT_MAC_PASS_CMD` (already set).
- Delete `tools/qa.sh` and `tools/test_qa.sh` only after `kit/tools/qa.sh --print-plan` and a Mac smoke/pr run match the old behaviour, including: dirty tree OK on smoke; no Mac pass note on smoke/pr; batch writes a pass note only at the end; release gate unchanged.
- Keep `tools/check_layouts.sh`, `tools/test.sh`, `tools/mac_pass.sh` if they still hold product behaviour. Do not paste them into the kit.
- `tools/test_cache.sh`: delete functions that moved to the kit; keep any project-only stamp tests, or retarget them at the kit helpers.

The project that already sources kit lib can switch `compile_swift` to the kit function in a small follow-up so both share the cache.

### Steps

1. Read kit `lib.sh`, both project `tools/lib.sh` files, project `tools/test_cache.sh`, kit `kit/ios/build.sh` / `mac_pass.sh` stamps. Write down which helpers are generic vs product.
2. Implement kit `compile_swift` + `compile_key` with tests. Hash input: compiler version, SDK, target, output path, source paths and contents (same idea as the project `compile_key` today).
3. Kit PR, Mac `check.sh`, grep, owner yes, tag.
4. In the leftover project, fill `KIT_QA_*` from the current `tools/qa.sh` plan text (`--print-plan` on the old script is the contract). Diff old vs new `--print-plan` for smoke, `pr N`, `batch N…`, `alpha`, `beta`.
5. Switch `tools/lib.sh` to source the kit. Run `tools/test.sh` (Mac compile) twice to confirm the cache skip, then once after a source change to confirm a rebuild.
6. Delete the leftover QA wrappers. Project PR. Mac QA. Owner yes.

### Pass / fail

Pass: kit compile tests pass (or skip compile on Linux and still pass the hash tests); leftover project's `--print-plan` for each mode matches the old plan; `tools/test.sh` still compiles and skips on the second run; `need_lane` comes from kit lib (one definition); grep of the *kit* diff has no product file lists or project names. Fail: smoke starts writing Mac pass notes; layout checks go through the generic kit driver and drop product shots; `LOGIC_FILES` appears in the kit; cache serves a stale binary after a source change; unsigned Debug/Release stamps diverge from kit iOS build stamps and a release gate lies.

### Risks

The leftover `tools/qa.sh` encodes product exceptions (for example a smoke that skips some real-photo cases). Those belong in `KIT_QA_SMOKE` / the project's `tools/test.sh`, not in kit `qa.sh`. `tools/lib.sh` currently copies `CLAUDE.local.md` and `.env.local` from the main checkout into a new worktree — check whether kit lib or `worktree.sh` already does this; if not, add a *generic* copy of those two git-ignored names, not a project-specific list. `load_device` (DEVICE, TEAM, BUNDLE from `CLAUDE.local.md`) may already exist in kit iOS tools; reuse, do not duplicate. Attribution lines stay in `KIT_ATTRIBUTION`.

---

## Item 8 — Manual TestFlight ad hoc workflow template

### Goal

Add a generic, manual-only GitHub Actions template for archiving and uploading a build to App Store Connect for internal testers. `workflow_dispatch` only. Never on push or pull_request. Never adds the build to an external beta group. Never runs `kit/ios/testflight_beta.py`. The owner must say yes before anyone dispatches it against a real app.

### Exact files

Kit:

- `templates/ios/.github/workflows/testflight-adhoc.yml`
- A short section in `README.md` or `templates/ios/` notes: how to copy the file, which repository secrets it expects (names only), that it is manual, internal-only, and not a beta submit
- Tests: a shell or Python check that the template has `workflow_dispatch`, has no `push:` / `pull_request:` triggers, does not call `testflight_beta.py`, does not name a project, runner, bundle ID, or team ID, and uses `vars.KIT_MAC_RUNNER` (or a `run_on_github` input that selects the GitHub Xcode image) the same way `tests.yml` / `swift.yml` do
- `CHANGELOG.md`, `kit/VERSION` (minor bump if this is its own release)

Project follow-up:

- Copy the template to `.github/workflows/testflight-adhoc.yml` only if the project wants it. If a project already has a working ad hoc workflow, diff it against the template and either switch or leave the project file. Do not dispatch the workflow in the landing PR.
- Docs in the project (`docs/RELEASING.md`, `docs/TESTING.md`) may point at the copied workflow. No secrets in git.

### Steps

1. Read the existing project ad hoc workflow and the kit `tests.yml` / `swift.yml` runner expression. Generalize:

   - Triggers: `workflow_dispatch` with a boolean `run_on_github` (GitHub Xcode image when the Mac is asleep) and an optional `build_number` override.
   - Runner: private repo + `vars.KIT_MAC_RUNNER` + not `run_on_github` → self-hosted; else the documented GitHub Xcode image (not a hard-coded project runner label). Public repos must not use a self-hosted runner.
   - Signing: manual signing from repository secrets (ASC API key, distribution cert, provisioning profile, keychain password). Comment on the required *secret names*, never values. Write material only under `$RUNNER_TEMP`. Delete the keychain, certs, profile, and API key in an `if: always()` step.
   - Build: unsigned tests / project test command if cheap and already required; archive and export with the project's `KIT_XCODE_PROJECT` / `KIT_SCHEME` or documented xcodebuild arguments. Pick an Xcode that has the SDK the project ships; do not assume `macos-latest`.
   - Upload to App Store Connect only. Print the version and build number. Say clearly that external beta was not submitted.
   - On failure, upload logs (archive, upload, test) as an artifact; no secret files in the artifact.
2. Strip every project name, product test binary name, bundle ID, team ID, and runner label. Use `kit.env` values or placeholders like `YourApp.xcodeproj`.
3. Add the static template tests (no network, no `gh workflow run`).
4. Kit PR. Mac `check.sh`. Grep. Owner yes to merge the template (this still does not upload anything).
5. A later project copy is a project PR. Dispatching it is a separate, owner-yes action.

### Pass / fail

Pass: template tests pass; `workflow_dispatch` only; no `testflight_beta.py`; grep finds no project names, no emails, no key material; cleanup step always runs; upload step cannot be reached on `push`. Fail: a default trigger uploads on merge; the job submits to an external group; secrets land in logs or artifacts; a self-hosted runner is attached to a public repo.

### Risks

Hosted `macos-latest` may ship a different SDK than testers use. The template must document the image / Xcode selection, not hide it. Manual signing and secret names differ across teams; keep them as comments and empty `secrets.*` references the copier can rename. Timeout should be generous (the project job uses 25 minutes) and stated in the file. This workflow must not become a required check. Never start it to "see if the template works" against a live app.

---

## Public-kit checklist (implementer)

Before opening any kit PR from this plan:

- [ ] No project or product names in files, tests, comments, or commit message
- [ ] No private paths (`Projects/`, everyday checkout paths), no personal emails, no Apple IDs
- [ ] No tokens, `.p8`, `.p12`, profiles, or secret values (secret *names* in a workflow comment are OK)
- [ ] `kit/tools/check.sh` passed on the Mac
- [ ] Diff grepped
- [ ] `kit/VERSION` + `CHANGELOG.md` + README / `kit.env.example` updated if behaviour is user-visible
- [ ] Commit with `kit/tools/commit.sh`, push with `kit/tools/push.sh`
- [ ] Do not merge; do not tag; do not dispatch an upload
