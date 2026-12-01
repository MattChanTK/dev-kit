#!/bin/bash
# The Swift workflow's merge gate (OPS-007). GitHub's Mac job runs only when the
# run-swift-checks label is added (not on later pushes), or ci-on-github is added while it is on. A new commit stays blocked
# until the label is added again or a Mac pass note exists for the new tree.
#   kit/ios/swift_gate.sh decide   env EVENT, ACTION, ADDED_LABEL, LABELS (comma list),
#     APP_CHANGED (true/false), SKIP_TESTS/SKIP_RELEASE/SKIP_LAYOUTS (dispatch inputs);
#     prints the decision:
#     run (Mac job runs), skip (Mac pass for this tree), wait (no fresh label yet),
#     override (skip-swift label), none (no app files, or a dispatch with nothing to do)
#   kit/ios/swift_gate.sh verdict  env DECISION, SWIFT_RESULT (the Mac job's result); exits 1 to block the merge.
#   kit/ios/swift_gate.sh app-changed  stdin: PR filenames, one per line; prints true if any needs the Swift check, else false.
#   kit/ios/swift_gate.sh ui-changed   stdin: PR filenames, one per line; prints true if any can change
#     what the layout check screenshots (views, overlay, camera/UI helpers, assets, template photos).
#   kit/ios/swift_gate.sh ci-files   the workflow's gate step: env PR, GH_TOKEN, GITHUB_REPOSITORY; writes app=true|false
#     to $GITHUB_OUTPUT (no PR, e.g. a dispatch: true).
#   kit/ios/swift_gate.sh ci-check   the workflow's gate step: decide's env; writes decision= and skip_tests= to
#     $GITHUB_OUTPUT and one line to $GITHUB_STEP_SUMMARY. Both run under kit/tools/lane.sh quick in the workflow.
# Tested by kit/ios/test_swift_gate.sh.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source "$here/../tools/lib.sh"
ready=run-swift-checks override=skip-swift on_github=ci-on-github
has_label() { case ",${LABELS:-}," in *",$1,"*) return 0 ;; esac; return 1; }
wanted() { [ "${1:-}" != true ]; }   # empty or false means the step is wanted
mac_pass() { "$here/mac_pass_check.sh" HEAD; }
mac_pass_cmd=${KIT_MAC_PASS_CMD:-kit/ios/mac_pass.sh}   # what the wait message tells you to run

# Paths that need the Swift check (KIT_APP_FILE_RE in kit.env, an ERE). Others print false.
APP_FILE_RE=${KIT_APP_FILE_RE:?set KIT_APP_FILE_RE in kit.env}

# Paths that can change screenshots (KIT_UI_FILE_RE in kit.env).
UI_FILE_RE=${KIT_UI_FILE_RE:-^$}

case "${1:-}" in
decide)
    if [ "${EVENT:-}" = "workflow_dispatch" ]; then
        pass=$(mac_pass)
        if wanted "${SKIP_RELEASE:-}" || wanted "${SKIP_LAYOUTS:-}"; then echo run
        elif wanted "${SKIP_TESTS:-}" && [ "$pass" != skip ]; then echo run
        elif [ "$pass" = skip ]; then echo skip
        else echo none
        fi
    elif [ "${APP_CHANGED:-true}" != "true" ]; then echo none
    elif has_label "$override"; then echo override
    elif has_label "$ready"; then
        pass=$(mac_pass)
        if [ "$pass" = skip ]; then echo skip
        elif [ "${ACTION:-}" = labeled ] && { [ "${ADDED_LABEL:-}" = "$ready" ] || [ "${ADDED_LABEL:-}" = "$on_github" ]; }; then echo run   # adding $on_github restarts the check on GitHub-hosted
        else echo wait
        fi
    else echo wait
    fi ;;
verdict)
    case "${DECISION:-}" in
        none) echo "No app files changed: no Swift check needed." ;;
        skip) echo "Mac pass found for this tree: ready to merge." ;;
        override) echo "Swift check skipped by the $override label." ;;
        run) [ "${SWIFT_RESULT:-}" = "success" ] && echo "Swift tests and Debug build passed: ready to merge." \
                 || { echo "Swift tests or Debug build: ${SWIFT_RESULT:-not run}. Merge blocked."; exit 1; } ;;
        wait) echo "Not checked yet. Run $mac_pass_cmd on the Mac, then add the $ready label (remove and add it again if a new commit landed after it was added). Or $override to merge without a check. Merge blocked."; exit 1 ;;
        *) echo "Unknown decision '${DECISION:-}'. Merge blocked."; exit 1 ;;
    esac ;;
app-changed)
    grep -qE "$APP_FILE_RE" && echo true || echo false ;;
ui-changed)
    grep -qE "$UI_FILE_RE" && echo true || echo false ;;
ci-files)
    out=${GITHUB_OUTPUT:?ci-files runs in GitHub Actions}
    if [ -z "${PR:-}" ]; then echo "app=true" >> "$out"; exit 0; fi
    files=$(gh api "repos/${GITHUB_REPOSITORY}/pulls/${PR}/files" --paginate --jq '.[].filename') || exit 1
    echo "app=$(printf '%s\n' "$files" | "$0" app-changed)" >> "$out" ;;
ci-check)
    out=${GITHUB_OUTPUT:?ci-check runs in GitHub Actions}
    decision=$("$0" decide) || exit 1
    echo "decision=${decision}" >> "$out"
    if [ "$("$here/mac_pass_check.sh" --local HEAD)" = skip ] || [ "${SKIP_TESTS:-}" = true ]; then
        echo "skip_tests=true" >> "$out"
    else
        echo "skip_tests=false" >> "$out"
    fi
    echo "Swift gate: ${decision}" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}" ;;
*) echo "usage: kit/ios/swift_gate.sh decide|verdict|app-changed|ui-changed|ci-files|ci-check"; exit 2 ;;
esac
