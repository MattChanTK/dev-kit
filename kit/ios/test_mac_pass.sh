#!/bin/bash
# kit/ios/mac_pass.sh in a throwaway clone: refuses a dirty tree, runs tests and the Debug build, records and pushes
# the note, and the optional reuse hooks (KIT_MAC_PASS_REUSE_TESTS, _REUSE_DEBUG, _AFTER_DEBUG). No network, no Xcode.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
checks=0 fails=0
is() { checks=$((checks+1)); [ "$2" = "$3" ] || { fails=$((fails+1)); echo "FAIL $1: got '$2' want '$3'"; }; }
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
export KIT_NO_ENV=1 KIT_LANE_RANK=2 KIT_XCODE_PROJECT=App.xcodeproj KIT_SCHEME=App
unset KIT_PROTECTED_CHECKOUT KIT_MAC_PASS_REUSE_TESTS KIT_MAC_PASS_REUSE_DEBUG KIT_MAC_PASS_AFTER_DEBUG MAC_PASS_SKIP_RUN

git init -q --bare --initial-branch=main "$tmp/remote.git"
git clone -q "$tmp/remote.git" "$tmp/repo" 2>/dev/null; cd "$tmp/repo"
mkdir -p kit/tools kit/ios
cp "$here/mac_pass.sh" "$here/mac_pass_check.sh" kit/ios/ && cp "$here/../tools/lib.sh" kit/tools/
# Fake build and test commands; each run leaves a mark in $tmp so the checks can count them.
printf '#!/bin/bash\n[ "$1" = -version ] && { echo "Xcode 0.0"; exit 0; }\necho x >> "%s/builds"\necho "BUILD SUCCEEDED"\n' "$tmp" > kit/ios/xcodebuild.sh
printf '#!/bin/bash\necho x >> "%s/tests"\nexit "${FAKE_TEST_STATUS:-0}"\n' "$tmp" > fake_test.sh
chmod +x kit/ios/*.sh fake_test.sh
printf 'build/\n' > .gitignore
git add -A && git commit -qm init && git push -q origin HEAD:main 2>/dev/null
export KIT_TEST_CMD=./fake_test.sh
count() { [ -f "$tmp/$1" ] && wc -l < "$tmp/$1" | tr -d ' ' || echo 0; }
reset() { rm -f "$tmp/tests" "$tmp/builds" "$tmp/after"; git notes --ref=refs/notes/mac-pass remove "$(git rev-parse 'HEAD^{tree}')" 2>/dev/null; }

echo dirty >> .gitignore
kit/ios/mac_pass.sh --no-push >/dev/null 2>&1; is "dirty tree refused" $? 1
git checkout -q .gitignore

reset; out=$(kit/ios/mac_pass.sh 2>&1); is "plain run passes" $? 0
is "plain run tests" "$(count tests)" 1
is "plain run builds" "$(count builds)" 1
is "note pushed" "$(git ls-remote "$tmp/remote.git" refs/notes/mac-pass | wc -l | tr -d ' ')" 1
is "pass for this tree" "$(kit/ios/mac_pass_check.sh --local HEAD 2>/dev/null)" skip

reset; out=$(FAKE_TEST_STATUS=1 kit/ios/mac_pass.sh --no-push 2>&1); is "failing tests stop it" $? 1
is "no build after failing tests" "$(count builds)" 0
is "no note after failing tests" "$(kit/ios/mac_pass_check.sh --local HEAD 2>/dev/null)" run

reset; out=$(KIT_MAC_PASS_REUSE_TESTS='echo PASS 9 tests' KIT_MAC_PASS_REUSE_DEBUG='true' KIT_MAC_PASS_AFTER_DEBUG="touch $tmp/after" \
    kit/ios/mac_pass.sh --no-push 2>&1); is "reused run passes" $? 0
is "reused tests not run" "$(count tests)" 0
is "reused build not run" "$(count builds)" 0
is "reused line shown" "$(grep -c 'Tests passed (PASS 9 tests)' <<< "$out")" 1
is "reused build shown" "$(grep -c 'DEBUG BUILD SUCCEEDED (reused)' <<< "$out")" 1
is "after-debug skipped when reused" "$([ -f "$tmp/after" ] && echo yes || echo no)" no
is "reused run records the note" "$(kit/ios/mac_pass_check.sh --local HEAD 2>/dev/null)" skip

reset; out=$(KIT_MAC_PASS_REUSE_TESTS='exit 1' KIT_MAC_PASS_REUSE_DEBUG='exit 1' KIT_MAC_PASS_AFTER_DEBUG="touch $tmp/after" \
    kit/ios/mac_pass.sh --no-push 2>&1); is "no stamp passes" $? 0
is "no stamp runs tests" "$(count tests)" 1
is "no stamp builds" "$(count builds)" 1
is "after-debug runs after a build" "$([ -f "$tmp/after" ] && echo yes || echo no)" yes

[ $fails -eq 0 ] && echo "PASS $checks mac_pass checks" || { echo "FAIL $fails of $checks mac_pass checks"; exit 1; }
