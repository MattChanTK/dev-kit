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
    # Track this run's own sleep by pid: a machine-wide pgrep also saw overlapping kit test runs.
    ( sleep 61 & echo $! > "$d/sleep.pid"; wait ) & p=$!
    log=$d/log
    : > "$log"
    watch_phone "$p" "$log" hung
    sleep 0.3
    alive=0
    sp=$(cat "$d/sleep.pid" 2>/dev/null)
    [ -n "$sp" ] && ps -o stat= -p "$sp" 2>/dev/null | grep -qv Z && alive=1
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

# Text sizes per shot line (4th column): only those sizes; grouped by size, default sizes first.
printf 'home | portrait | -a 1\nbig | portrait | -b 2 | xxl, large\n' > "$tmp/sizes_shots.txt"
plan=$(KIT_LAYOUT_SHOTS="$tmp/sizes_shots.txt" kit/ios/check_layouts.sh 'Phone A' --print-plan 2>/dev/null | tr '\n' ';')
is "per-line text sizes" "$plan" "Phone A|large|home|portrait|-a 1;Phone A|large|big|portrait|-b 2;Phone A|xl|home|portrait|-a 1;Phone A|xxl|big|portrait|-b 2;"
is "per-line size filter" "$(KIT_LAYOUT_SHOTS="$tmp/sizes_shots.txt" kit/ios/check_layouts.sh 'Phone A' --print-plan --text-size xxl 2>/dev/null)" "Phone A|xxl|big|portrait|-b 2"

# Session mode helpers: the command file (args split like a shell), and the ready / ack marker wait.
session_probe() (
    eval "$(awk '/^(wait_for_marker|write_command)\(\) \{/{p=1} p{print} p && /^\}$/{p=0}' "$script")"
    d=$(mktemp -d)
    write_command "$d/cmd.json" T1 selected landscapeLeft "-shot 'A B' -icons YES"
    cmd=$(python3 -c 'import json,sys; c=json.load(open(sys.argv[1])); print(c["token"], c["state"], c["orientation"], "|".join(c["args"]))' "$d/cmd.json")
    ( sleep 0.3; printf '{"session":"S1"}' > "$d/ready.json" ) &
    wait_for_marker "$d/ready.json" session S1 2; ready=$?
    wait_for_marker "$d/ready.json" session S2 0.4; other=$?
    [ -f "$d/cmd.json.tmp" ] && tmpfile=left || tmpfile=gone
    rm -rf "$d"
    echo "$cmd;$ready $other;$tmpfile"
)
is "session command and markers" "$(session_probe 2>/dev/null)" "T1 selected landscapeLeft -shot|A B|-icons|YES;0 1;gone"
grep -q 'run_session "\$name" "\$udid"' "$script" && grep -q 'app never ready' "$script" && grep -q 'command not acknowledged' "$script" \
    && ok || fail "session mode: run_session wired with its never-ready and no-ack failures"

# Session mode end to end with a fake simulator: a fake app writes ready, acks each command and dumps its frames.
fake_session() (
    eval "$(awk '/^(wait_for_marker|write_command|wait_for_probe|screenshot|run_session)\(\) \{/{p=1} p{print} p && /^\}$/{p=0}' "$script")"
    KIT_DIR=$tmp/kit; fdata=$(mktemp -d); mkdir -p "$fdata/Documents"; out=$(mktemp -d)
    dump_name=dump.json; bundle=b; launch_args="-x 1"; ready_timeout=2; step_timeout=2
    rules=$fdata/rules.json
    printf '{"container":"p","states":{"home":{"required":["p","a"]},"sheet":{"required":["s"]}}}' > "$rules"
    shots=$'large|home|portrait|-a 1\nlarge|sheet|portrait|\nxl|home|landscapeLeft|'
    mode=${1:-good}
    sim() {
        case "$1" in
            get_app_container) echo "$fdata" ;;
            launch) if [ "$mode" != dead ]; then fake_app "$fdata/Documents" "$mode" "$@" >/dev/null 2>&1 & fi ;;
            io) touch "${@: -1}" ;;
        esac
        return 0
    }
    fake_app() {
        python3 -c '
import json, os, sys, time
d, mode, argv = sys.argv[1], sys.argv[2], sys.argv[3:]
session = argv[argv.index("-kitLayoutSessionID") + 1]
json.dump({"session": session}, open(os.path.join(d, "kit-layout-ready.json"), "w"))
seen, size = set(), "large"
end = time.time() + 8
while time.time() < end and os.path.isdir(d) and not os.path.exists(os.path.join(d, "..", "stop")):
    try:
        c = json.load(open(os.path.join(d, "kit-layout-command.json")))
    except (OSError, ValueError):
        time.sleep(0.05); continue
    if c["token"] in seen:
        time.sleep(0.05); continue
    seen.add(c["token"])
    if mode == "noack" and c["state"] == "sheet":
        continue
    json.dump({"token": c["token"]}, open(os.path.join(d, "kit-layout-ack.json"), "w"))
    ids = ["p", "a"] if c["state"] == "home" else ["p"]   # sheet forgets "s": a rule failure
    frames = [{"id": i, "x": 0, "y": 0, "width": 100 if i == "p" else 10, "height": 100 if i == "p" else 10} for i in ids]
    json.dump({"token": c["token"], "state": c["state"], "frames": frames}, open(os.path.join(d, "dump.json"), "w"))
' "$@"
    }
    run_session "Phone A" UDID; rc=$?
    touch "$fdata/stop"
    rm -rf "$fdata" "$out"
    echo "rc=$rc"
)
good=$(fake_session good 2>/dev/null)
is "session: passes and fails per shot" "$(printf '%s\n' "$good" | grep -cE '^PASS Phone A / (large / portrait / home|xl / landscapeLeft / home)$')" 2
expect_line() { printf '%s\n' "$2" | grep -q -- "$3" && ok || fail "$1: no '$3' in: $2"; }
expect_line "session: rule failure reported" "$good" "FAIL Phone A / large / portrait / sheet: s missing"
expect_line "session: exit 1 on a failure" "$good" "rc=1"
expect_line "session: no ack fails that shot" "$(fake_session noack 2>/dev/null)" "command not acknowledged"
# Exit status per phone comes from a status file, not `wait` (bash 3.2 can lose it: exit 1 with 0 FAIL lines);
# build/ exists before the build log is written (a fresh clone failed in 3 s).
grep -q 'echo \$? > "\$log.status"' "$script" && grep -q 'cat "\$log.status"' "$script" && ! grep -q 'wait "\${pids\[\$i\]}" || st=1' "$script" \
    && ok || fail "phone status from its status file"
awk '/mkdir -p build/{m=NR} /layout-build.log/{if(!b)b=NR} END{exit(m && m < b ? 0 : 1)}' "$script" && ok || fail "build/ made before the build log"
dead=$(fake_session dead 2>/dev/null)
expect_line "session: never ready after one relaunch" "$dead" "app never ready"
expect_line "session: relaunched once" "$dead" "relaunching once"

[ $fails -eq 0 ] && echo "PASS $checks check_layouts checks" || { echo "FAIL $fails of $checks check_layouts checks"; exit 1; }
