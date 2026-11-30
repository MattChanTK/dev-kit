#!/bin/bash
# kit/ios/check_layouts.sh shot planning and Linux-safe order / handshake / timeout checks. No Xcode needed.
set -uo pipefail
unset KIT_NO_ENV
kit=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/kit-layout-test.XXXXXX"); trap 'rm -rf "$tmp"' EXIT
cd "$tmp" && git init -q && cp -R "$kit" kit
printf 'home | portrait,landscapeLeft | -demo YES\n# comment\nsheet | portrait |\n' > layout_shots.txt
echo '{}' > layout_rules.json
printf 'KIT_LAYOUT_PHONES_ALPHA="Phone A; Phone B"\nKIT_LAYOUT_TEXT_SIZES="large xl"\n' > kit.env
checks=0 fails=0
is() { checks=$((checks+1)); [ "$2" = "$3" ] || { fails=$((fails+1)); echo "FAIL $1: got '$2' want '$3'"; }; }
ok() { checks=$((checks+1)); }
fail() { checks=$((checks+1)); echo "FAIL $1"; fails=$((fails+1)); }

is "phone count" "$(kit/ios/check_layouts.sh --set alpha --phone-count)" 2
is "plan rows" "$(kit/ios/check_layouts.sh --set alpha --print-plan 2>/dev/null | wc -l | tr -d ' ')" 12
is "comment skipped" "$(kit/ios/check_layouts.sh --set alpha --print-plan 2>/dev/null | grep -c comment)" 0
is "args kept" "$(kit/ios/check_layouts.sh 'Phone A' --print-plan --state home --orientation landscapeLeft --text-size xl 2>/dev/null)" "Phone A|xl|home|landscapeLeft|-demo YES"
kit/ios/check_layouts.sh --set beta --print-plan >/dev/null 2>&1; is "unknown set fails" $? 2
kit/ios/check_layouts.sh 'Phone A' --print-plan --state nope >/dev/null 2>&1; is "no matching shots fails" $? 2

# Phone list order is the requested order, not a discovered JSON order.
first=$(kit/ios/check_layouts.sh --set alpha --print-plan 2>/dev/null | head -1)
case "$first" in
    Phone\ A\|*) ok ;;
    *) fail "phone order should start with Phone A (got $first)" ;;
esac
printf 'KIT_LAYOUT_PHONES_ALPHA="Phone B; Phone A"\nKIT_LAYOUT_TEXT_SIZES="large"\n' > kit.env
rev=$(kit/ios/check_layouts.sh --set alpha --print-plan 2>/dev/null | awk -F'|' 'NF{print $1}' | uniq | tr '\n' ',')
is "reversed phone order" "$rev" "Phone B,Phone A,"
printf 'KIT_LAYOUT_PHONES_ALPHA="Phone A; Phone B"\nKIT_LAYOUT_TEXT_SIZES="large xl"\n' > kit.env

# Caller cwd: a second tree with its own kit.env should win when the script is invoked from there.
mkdir -p "$tmp/other"
printf 'KIT_LAYOUT_PHONES_ALPHA="Phone Z"\nKIT_LAYOUT_TEXT_SIZES="large"\n' > "$tmp/other/kit.env"
cp layout_shots.txt layout_rules.json "$tmp/other/"
is "caller cwd" "$(cd "$tmp/other" && "$tmp/kit/ios/check_layouts.sh" --set alpha --phone-count)" 1

script=$tmp/kit/ios/check_layouts.sh

# Handshake: the script waits for the dump token before it runs layout_rules.py (the app's ack).
if awk '
    /wait_for_dump\(\)/{f=1}
    f && /json.load\(open\(dump\)\).get\("token"\) == token/{t=1}
    /wait_for_dump "\$dump" "\$token"/{c=1}
    /layout_rules.py/{r=1}
    END{exit(f && t && c && r ? 0 : 1)}
' "$script"; then
    ok
else
    fail "check_layouts.sh does not wait for the dump token before layout_rules.py"
fi

# Behavioral handshake: wait_for_dump succeeds only when the token appears, and rejects a stale token.
wait_probe() (
    eval "$(awk '/^wait_for_dump\(\) \{/{p=1} p{print} p && /^\}$/{p=0}' "$script")"
    d=$(mktemp)
    printf '{"token":"old"}\n' > "$d"
    ( sleep 0.3; printf '{"token":"now"}\n' > "$d" ) &
    wait_for_dump "$d" now 2
    fresh=$?
    printf '{"token":"old"}\n' > "$d"
    wait_for_dump "$d" now 0.4
    stale=$?
    rm -f "$d"
    echo "$fresh $stale"
)
probe=$(wait_probe 2>/dev/null)
is "dump token handshake" "$probe" "0 1"

# Per-phone hard limit kills a hung phone's process tree and leaves a finished one alone.
hard_limit_probe() (
    phone_timeout=2
    eval "$(awk '/^(kill_tree|watch_phone)\(\)/{p=1} p{print} /^\}$/{p=0}' "$script")"
    d=$(mktemp -d); q=$(mktemp -d)
    ( sleep 61 & wait ) & p=$!
    log=$d/log
    : > "$log"
    watch_phone "$p" "$log" hung
    sleep 0.3
    alive=$(pgrep -f "^sleep 61$" | wc -l | tr -d " ")
    kill_tree "$p"; wait "$p" 2>/dev/null || true
    ( sleep 0.2 ) & p=$!
    watch_phone "$p" "$q/log" quick
    wait "$p" 2>/dev/null || true
    timed=0
    grep -q "timed out" "$log" 2>/dev/null && timed=1
    leftover=0
    [ -f "$q/log" ] && leftover=1
    echo "$timed $alive $leftover"
    rm -rf "$d" "$q"
)
hard_limit=$(hard_limit_probe 2>/dev/null)
is "per-phone hard limit" "$hard_limit" "1 0 0"

[ $fails -eq 0 ] && echo "PASS $checks check_layouts checks" || { echo "FAIL $fails of $checks check_layouts checks"; exit 1; }
