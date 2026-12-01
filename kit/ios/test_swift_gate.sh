#!/bin/bash
# kit/ios/swift_gate.sh decisions and path matching, with made-up settings.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
export KIT_NO_ENV=1 KIT_APP_FILE_RE='^(App/|App\.xcodeproj/|tests/)' KIT_UI_FILE_RE='^App/.*View\.swift$'
checks=0 fails=0
# Run copies of the gate in a throwaway repo with no Mac pass notes: mac_pass_check.sh reads the repo it lives in, so in a
# real checkout a note on HEAD's tree (e.g. right after a Mac pass) turns "run" into "skip".
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
git -C "$tmp" init -q && git -C "$tmp" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m init && cd "$tmp"
mkdir -p "$tmp/ios" "$tmp/tools" && cp "$here/swift_gate.sh" "$here/mac_pass_check.sh" "$tmp/ios/" && cp "$here/../tools/lib.sh" "$tmp/tools/"
gate="$tmp/ios/swift_gate.sh"
is() { checks=$((checks+1)); [ "$2" = "$3" ] || { fails=$((fails+1)); echo "FAIL $1: got '$2' want '$3'"; }; }
is "app file" "$(printf 'App/A.swift\n' | "$gate" app-changed)" true
is "docs only" "$(printf 'docs/x.md\nREADME.md\n' | "$gate" app-changed)" false
is "ui file" "$(printf 'App/HomeView.swift\n' | "$gate" ui-changed)" true
is "logic not ui" "$(printf 'App/Model.swift\n' | "$gate" ui-changed)" false
is "no app files" "$(EVENT=pull_request APP_CHANGED=false "$gate" decide)" none
is "override" "$(EVENT=pull_request APP_CHANGED=true LABELS=skip-swift "$gate" decide)" override
is "no label waits" "$(EVENT=pull_request APP_CHANGED=true LABELS= "$gate" decide 2>/dev/null)" wait
is "label added runs" "$(EVENT=pull_request ACTION=labeled ADDED_LABEL=run-swift-checks APP_CHANGED=true LABELS=run-swift-checks "$gate" decide 2>/dev/null)" run
is "ci-on-github added with the label on runs" "$(EVENT=pull_request ACTION=labeled ADDED_LABEL=ci-on-github APP_CHANGED=true LABELS=run-swift-checks,ci-on-github "$gate" decide 2>/dev/null)" run
is "ci-on-github alone waits" "$(EVENT=pull_request ACTION=labeled ADDED_LABEL=ci-on-github APP_CHANGED=true LABELS=ci-on-github "$gate" decide 2>/dev/null)" wait
is "other label added waits" "$(EVENT=pull_request ACTION=labeled ADDED_LABEL=bug APP_CHANGED=true LABELS=run-swift-checks,bug "$gate" decide 2>/dev/null)" wait
is "push after label waits" "$(EVENT=pull_request ACTION=synchronize APP_CHANGED=true LABELS=run-swift-checks "$gate" decide 2>/dev/null)" wait
DECISION=wait "$gate" verdict >/dev/null; is "wait blocks" $? 1
is "wait names the default mac pass" "$(DECISION=wait "$gate" verdict | grep -c 'Run kit/ios/mac_pass.sh')" 1
is "wait names KIT_MAC_PASS_CMD" "$(DECISION=wait KIT_MAC_PASS_CMD=tools/mac_pass.sh "$gate" verdict | grep -c 'Run tools/mac_pass.sh')" 1
DECISION=run SWIFT_RESULT=success "$gate" verdict >/dev/null; is "pass ok" $? 0
o=$tmp/out
: > "$o"; GITHUB_OUTPUT=$o PR= "$gate" ci-files; is "ci-files with no PR" "$(cat "$o")" app=true
: > "$o"; GITHUB_OUTPUT=$o GITHUB_STEP_SUMMARY=$tmp/sum EVENT=pull_request APP_CHANGED=false "$gate" ci-check >/dev/null 2>&1
is "ci-check outputs" "$(tr '\n' ' ' < "$o")" "decision=none skip_tests=false "
is "ci-check summary" "$(cat "$tmp/sum")" "Swift gate: none"
: > "$o"; GITHUB_OUTPUT=$o EVENT=pull_request APP_CHANGED=false SKIP_TESTS=true "$gate" ci-check >/dev/null 2>&1
is "ci-check skip_tests input" "$(grep skip_tests "$o")" skip_tests=true
[ $fails -eq 0 ] && echo "PASS $checks swift_gate checks" || { echo "FAIL $fails of $checks swift_gate checks"; exit 1; }
