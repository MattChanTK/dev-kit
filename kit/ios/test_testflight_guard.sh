#!/bin/bash
# kit/ios/testflight.sh confirmation and --dry-run, without talking to Apple.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
tf="$root/kit/ios/testflight.sh"
fails=0
checks=0
tmp=$(mktemp -d "${TMPDIR:-/tmp}/kit-tf-test.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

ok() { checks=$((checks + 1)); }
fail() { checks=$((checks + 1)); echo "FAIL $1"; fails=$((fails + 1)); }

# Isolate the heavy lane from any real Mac run.
unset KIT_LANE_RANK
unset KIT_LANE_FD
export KIT_LANE_DIR="$tmp/lanes"
export KIT_LANE_LIGHT_SLOTS=3
# Keep this test out of the real protected checkout.
export KIT_PROTECTED_CHECKOUT="$tmp/does-not-exist"

cd "$root"

"$tf" --help >/dev/null && ok || fail "help should exit 0"

# No tty, no flag: refuse without taking a long-running lock. Stdin is /dev/null, so an open pipe from the caller (an agent shell) cannot make read wait forever.
set +e
out=$("$tf" 2>&1 </dev/null)
st=$?
set -e
if [ "$st" -eq 2 ] && printf '%s\n' "$out" | grep -q -- "--i-confirm-upload"; then
    ok
else
    fail "missing confirmation should exit 2 and mention the flag: [$st] $out"
fi

# Typed "no" aborts.
set +e
out=$(printf 'no\n' | "$tf" 2>&1)
st=$?
set -e
if [ "$st" -eq 2 ] && printf '%s\n' "$out" | grep -q aborted; then
    ok
else
    fail "a non-yes answer should abort: [$st] $out"
fi

# --i-confirm-upload --dry-run should confirm and stop before archive.
set +e
out=$("$tf" --i-confirm-upload --dry-run 2>&1)
st=$?
set -e
if [ "$st" -eq 0 ] && printf '%s\n' "$out" | grep -q "dry-run confirmed"; then
    ok
else
    fail "confirmed dry-run should pass: [$st] $out"
fi

# No secrets in the confirmation output.
if printf '%s\n' "$out" | grep -qiE 'AKIA|sk-or-v1-|ghp_|@gmail|-----BEGIN'; then
    fail "dry-run output looked like it printed a secret"
else
    ok
fi

[ $fails -eq 0 ] && echo "PASS $checks testflight guard checks" || { echo "FAIL $fails of $checks testflight guard checks"; exit 1; }
