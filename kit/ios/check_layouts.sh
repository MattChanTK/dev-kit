#!/bin/bash
# Layout check on iPhone simulators: for each phone x text size x shot, launch the DEBUG app in that state, wait for its
# layout dump, screenshot it, and check the dump with kit/tools/layout_rules.py. Screens go to build/layout-shots/.
#   kit/ios/check_layouts.sh --set alpha            the phones in KIT_LAYOUT_PHONES_ALPHA (";"-separated names)
#   kit/ios/check_layouts.sh "iPhone 17e" …         just these phones
#   --text-size S / --state S / --orientation O     only the matching shots (a cheap recheck of one failure)
#   --jobs N                                        phones at a time (default KIT_LAYOUT_JOBS or 3)
#   --print-plan                                    print the shots, then exit (no build, no simulators; works on Linux)
#   --phone-count                                   print how many phones the selection has, then exit
# Settings (kit.env): KIT_LAYOUT_SHOTS (default layout_shots.txt: "state | orientations | launch args | text sizes"
# per line; text sizes default KIT_LAYOUT_TEXT_SIZES, "large"), KIT_LAYOUT_RULES (default layout_rules.json),
# KIT_LAYOUT_DUMP (default layout-dump.json, in the app's Documents), KIT_LAYOUT_PHONE_TIMEOUT (default 600 s),
# KIT_SIM_BUNDLE, KIT_LAYOUT_LAUNCH_ARGS (on every launch), KIT_LAYOUT_GRANT (simctl privacy services, e.g. camera).
# The app's side (DEBUG only): read -kitLayoutToken, -kitLayoutState, -kitLayoutOrientation, show that state,
# then write {"token", "frames":[{id,x,y,width,height}]} to Documents/<KIT_LAYOUT_DUMP>. See templates/ios/LayoutDump.swift.
# Session mode (KIT_LAYOUT_SESSION=1): one launch per phone (-kitLayoutSession YES -kitLayoutSessionID ID). The app
# writes Documents/kit-layout-ready.json {"session": ID} once drawn, then per shot reads kit-layout-command.json
# {"token", "state", "orientation", "args": [...]}, answers kit-layout-ack.json {"token"} and writes the dump.
# Not ready in KIT_LAYOUT_READY_TIMEOUT (300 s): one relaunch, then the phone fails. KIT_LAYOUT_STEP_TIMEOUT (20 s).
# A missing dump or a timeout is a real failure, not a flake: bring it to the owner instead of rerunning. Ask first.
set -uo pipefail
# Use the caller's tree when this script is invoked from another worktree
# (lib.sh cds to the script's git toplevel).
_layout_caller=$PWD
source "$(dirname "$0")/../tools/lib.sh"
if [ "$_layout_caller" != "$PWD" ] && [ -f "$_layout_caller/kit.env" ]; then
    cd "$_layout_caller"
    if [ -z "${KIT_NO_ENV:-}" ] && [ -f kit.env ]; then
        set -a
        # shellcheck disable=SC1091
        source kit.env
        set +a
    fi
fi
unset _layout_caller

# wait_for_dump dump token seconds: 0 if the dump shows this token, else 1.
wait_for_dump() {
    local dump=$1 token=$2 seconds=$3
    python3 -c '
import json, sys, time
dump, token, seconds = sys.argv[1], sys.argv[2], float(sys.argv[3])
deadline = time.time() + seconds
while time.time() < deadline:
    try:
        if json.load(open(dump)).get("token") == token:
            sys.exit(0)
    except (OSError, ValueError):
        pass
    time.sleep(0.2)
sys.exit(1)
' "$dump" "$token" "$seconds"
}

# kill_tree pid: the process and everything under it (simctl, python polls).
kill_tree() {
    local child
    for child in $(pgrep -P "$1" 2>/dev/null); do kill_tree "$child"; done
    kill -KILL "$1" 2>/dev/null || true
}

# watch_phone pid log name: after phone_timeout seconds, kill that phone's run and mark it timed out.
watch_phone() {
    local pid=$1 log=$2 name=$3 waited=0
    while kill -0 "$pid" 2>/dev/null; do
        if [ "$waited" -ge "$phone_timeout" ]; then
            kill_tree "$pid"
            echo "FAIL $name: timed out after ${phone_timeout}s" >> "$log"
            return 0
        fi
        sleep 1
        waited=$((waited + 1))
    done
}

shots_file=${KIT_LAYOUT_SHOTS:-layout_shots.txt}
rules=${KIT_LAYOUT_RULES:-layout_rules.json}
sizes=${KIT_LAYOUT_TEXT_SIZES:-large}
dump_name=${KIT_LAYOUT_DUMP:-layout-dump.json}
jobs=${KIT_LAYOUT_JOBS:-3}
phone_timeout=${KIT_LAYOUT_PHONE_TIMEOUT:-600}
shot_timeout=${KIT_LAYOUT_SHOT_TIMEOUT:-60}
session_mode=${KIT_LAYOUT_SESSION:-0}
ready_timeout=${KIT_LAYOUT_READY_TIMEOUT:-300}
step_timeout=${KIT_LAYOUT_STEP_TIMEOUT:-20}
launch_args=${KIT_LAYOUT_LAUNCH_ARGS:-}
grant=${KIT_LAYOUT_GRANT:-}
bundle=${KIT_SIM_BUNDLE:-com.example.${KIT_SCHEME:-app}}
out=build/layout-shots
phones=() only_size= only_state= only_orient= plan=0 count=0 set_name=
while [ $# -gt 0 ]; do
    case "$1" in
        --set) set_name=$2; shift 2 ;;
        --text-size) only_size=$2; shift 2 ;;
        --state|--pass) only_state=$2; shift 2 ;;
        --orientation) only_orient=$2; shift 2 ;;
        --jobs) jobs=$2; shift 2 ;;
        --print-plan) plan=1; shift ;;
        --phone-count) count=1; shift ;;
        --device) phones+=("$2"); shift 2 ;;
        --help|-h) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        --*) echo "check_layouts.sh: unknown option $1"; exit 2 ;;
        *) phones+=("$1"); shift ;;
    esac
done
if [ -n "$set_name" ]; then
    var="KIT_LAYOUT_PHONES_$(printf '%s' "$set_name" | tr '[:lower:]-' '[:upper:]_')"
    [ -n "${!var:-}" ] || { echo "check_layouts.sh: no $var in kit.env"; exit 2; }
    IFS=';' read -r -a from_set <<< "${!var}"
    for p in "${from_set[@]+"${from_set[@]}"}"; do p=$(echo "$p" | sed 's/^ *//; s/ *$//'); [ -n "$p" ] && phones+=("$p"); done
fi
[ ${#phones[@]} -gt 0 ] || { echo "check_layouts.sh: name phones or --set <name>"; exit 2; }
[ $count = 1 ] && { echo "${#phones[@]}"; exit 0; }
[ -f "$shots_file" ] || { echo "check_layouts.sh: no $shots_file"; exit 2; }
[ -f "$rules" ] || { echo "check_layouts.sh: no $rules"; exit 2; }

# shot_list: "size|state|orientation|args" for every selected shot, grouped by text size (the default sizes first,
# then any a line names in its 4th column), so each phone changes size as few times as it can.
shot_list() {
    local size state orients args line_sizes o all
    all=$( { for size in $sizes; do echo "$size"; done
             grep -v '^[[:space:]]*#' "$shots_file" | awk -F'|' 'NF>=4{print $4}' | tr ', ' '\n\n'; } | awk 'NF && !seen[$0]++')
    for size in $all; do
        [ -z "$only_size" ] || [ "$size" = "$only_size" ] || continue
        while IFS='|' read -r state orients args line_sizes; do
            state=$(echo "$state" | xargs); orients=$(echo "${orients:-portrait}" | tr -d ' '); args=$(echo "${args:-}" | sed 's/^ *//; s/ *$//')
            [ -n "$state" ] && [ "${state:0:1}" != "#" ] || continue
            [ -z "$only_state" ] || [ "$state" = "$only_state" ] || continue
            line_sizes=$(echo "${line_sizes:-}" | tr ',' ' ' | xargs)
            [ -n "$line_sizes" ] || line_sizes=$sizes
            [[ " $line_sizes " == *" $size "* ]] || continue
            for o in ${orients//,/ }; do
                [ -z "$only_orient" ] || [ "$o" = "$only_orient" ] || continue
                echo "$size|$state|$o|$args"
            done
        done < "$shots_file"
    done
}
shots=$(shot_list)
[ -n "$shots" ] || { echo "check_layouts.sh: no shots match"; exit 2; }
if [ $plan = 1 ]; then
    for p in "${phones[@]+"${phones[@]}"}"; do echo "$shots" | sed "s/^/$p|/"; done
    echo "PLAN ${#phones[@]} phones x $(echo "$shots" | wc -l | tr -d ' ') shots, $jobs at a time" >&2
    exit 0
fi
[ "$(uname -s)" = Darwin ] || { echo "check_layouts.sh needs a Mac with Xcode"; exit 1; }
refuse_protected_checkout || exit 1
need_lane heavy "$KIT_DIR/ios/check_layouts.sh" ${set_name:+--set "$set_name"} "${phones[@]+"${phones[@]}"}" \
    ${only_size:+--text-size "$only_size"} ${only_state:+--state "$only_state"} ${only_orient:+--orientation "$only_orient"} --jobs "$jobs"
sim() { "$KIT_DIR/ios/simctl.sh" "$@"; }

mkdir -p build   # a fresh clone has no build/ yet: the build log goes there
echo "== build for the simulator =="
"$KIT_DIR/ios/xcodebuild.sh" -project "$KIT_XCODE_PROJECT" -scheme "$KIT_SCHEME" -configuration Debug \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath build PRODUCT_BUNDLE_IDENTIFIER="$bundle" \
    CODE_SIGNING_ALLOWED=NO build > build/layout-build.log 2>&1 \
    || { grep -E "error:" build/layout-build.log | sort -u | head; echo "LAYOUT BUILD FAILED"; exit 1; }
app=$(ls -d build/Build/Products/Debug-iphonesimulator/*.app | head -1)

# udid_for <name>: an existing simulator with that name, else a new one on the newest iOS runtime.
udid_for() {
    local u
    u=$(sim list devices available -j | python3 -c 'import json,sys; n=sys.argv[1]; d=json.load(sys.stdin)["devices"]
print(next((x["udid"] for r in sorted(d, reverse=True) for x in d[r] if x["name"] == n), ""))' "$1")
    if [ -z "$u" ]; then
        local rt; rt=$(sim list runtimes -j | python3 -c 'import json,sys; r=[x for x in json.load(sys.stdin)["runtimes"] if x.get("platform")=="iOS" and x.get("isAvailable")]; print(r[-1]["identifier"] if r else "")')
        u=$(sim create "$1" "$1" "$rt" 2>/dev/null) || return 1
    fi
    echo "$u"
}

# wait_for_marker file key value seconds: 0 once the JSON file's key has that value (session ready / ack).
wait_for_marker() {
    python3 -c '
import json, sys, time
path, key, value = sys.argv[1], sys.argv[2], sys.argv[3]
deadline = time.time() + float(sys.argv[4])
while time.time() < deadline:
    try:
        if json.load(open(path)).get(key) == value:
            sys.exit(0)
    except (OSError, ValueError, AttributeError):
        pass
    time.sleep(0.2)
sys.exit(1)
' "$@"
}

# write_command path token state orientation args: the next shot, written atomically for the app's watcher.
write_command() {
    python3 -c '
import json, os, shlex, sys
path, token, state, orientation, args = sys.argv[1:6]
tmp = path + ".tmp"
with open(tmp, "w") as f:
    json.dump({"token": token, "state": state, "orientation": orientation, "args": shlex.split(args)}, f)
    f.flush(); os.fsync(f.fileno())
os.replace(tmp, path)
' "$@"
}

# wait_for_probe dump token state size seconds: 0 once layout_rules.py --probe says the dump is this shot's.
wait_for_probe() {
    local dump=$1 token=$2 state=$3 size=$4 deadline=$((SECONDS + $5))
    while [ $SECONDS -le $deadline ]; do
        python3 "$KIT_DIR/tools/layout_rules.py" --rules "$rules" --dump "$dump" --state "$state" --token "$token" \
            --text-size "$size" --probe && return 0
        sleep 0.2
    done
    return 1
}

# screenshot udid png: plain first; a two-screen simulator needs its primary display named.
screenshot() {
    sim io "$1" screenshot "$2" >/dev/null 2>&1 || sim io "$1" screenshot --display=primary "$2" >/dev/null 2>&1
}

# run_session <name> <udid>: every shot on one phone from one launch; FAIL/PASS lines on stdout.
run_session() {
    local name=$1 udid=$2 data dump cmd ready ack session= size state o args token dir png where last_size= st=0 attempt
    local first_state first_o first_args
    data=$(sim get_app_container "$udid" "$bundle" data 2>/dev/null) || { echo "FAIL $name: no data container"; return 1; }
    dump="$data/Documents/$dump_name"; cmd="$data/Documents/kit-layout-command.json"
    ready="$data/Documents/kit-layout-ready.json"; ack="$data/Documents/kit-layout-ack.json"
    IFS='|' read -r size first_state first_o first_args <<< "$(echo "$shots" | head -1)"
    sim ui "$udid" content_size "$size" >/dev/null 2>&1; last_size=$size
    for attempt in 1 2; do
        session="s$(python3 -c 'import secrets; print(secrets.token_hex(6))')"
        rm -f "$ready" "$ack" "$cmd" "$dump"
        # shellcheck disable=SC2086
        sim launch --terminate-running-process "$udid" "$bundle" $launch_args -kitLayoutSession YES \
            -kitLayoutSessionID "$session" -kitLayoutToken "$session" -kitLayoutState "$first_state" \
            -kitLayoutOrientation "$first_o" $first_args >/dev/null 2>&1 || { echo "FAIL $name: launch failed"; break; }
        if wait_for_marker "$ready" session "$session" "$ready_timeout"; then
            echo "NOTE $name: app ready"; break
        fi
        session=
        [ "$attempt" = 1 ] && echo "NOTE $name: app not ready ${ready_timeout}s after launch; relaunching once"
    done
    [ -n "$session" ] || { echo "FAIL $name: app never ready"; return 1; }
    while IFS='|' read -r size state o args; do
        where="$name / $size / $o / $state"
        [ "$size" = "$last_size" ] || { sim ui "$udid" content_size "$size" >/dev/null 2>&1; last_size=$size; }
        token=$(python3 -c 'import secrets; print(secrets.token_hex(6))')
        rm -f "$dump"
        write_command "$cmd" "$token" "$state" "$o" "$args"
        dir="$out/$name/$size"; mkdir -p "$dir"; png="$dir/$state-$o.png"
        if ! wait_for_marker "$ack" token "$token" "$step_timeout"; then
            screenshot "$udid" "$png"; echo "FAIL $where: command not acknowledged"; st=1; continue
        fi
        if ! wait_for_probe "$dump" "$token" "$state" "$size" "$step_timeout"; then
            screenshot "$udid" "$png"; echo "FAIL $where: no layout dump"; st=1; continue
        fi
        screenshot "$udid" "$png" || echo "WARN $where: screenshot failed"
        cp "$dump" "$dir/$state-$o.json" 2>/dev/null
        python3 "$KIT_DIR/tools/layout_rules.py" --rules "$rules" --dump "$dump" --state "$state" --orientation "$o" \
            --token "$token" --text-size "$size" --where "$where" || st=1
    done <<< "$shots"
    return $st
}

# run_phone <name>: every shot on one phone; FAIL/PASS lines on stdout.
run_phone() {
    local name=$1 udid size state o args token dir data dump png waited last_size=
    udid=$(udid_for "$name") || { echo "FAIL $name: no simulator"; return 1; }
    sim boot "$udid" >/dev/null 2>&1; sim bootstatus "$udid" -b >/dev/null 2>&1
    sim install "$udid" "$app" || { echo "FAIL $name: install failed"; return 1; }
    local service
    for service in $grant; do sim privacy "$udid" grant "$service" "$bundle" >/dev/null 2>&1; done
    if [ "$session_mode" = 1 ]; then
        local rs=0; run_session "$name" "$udid" || rs=1
        sim ui "$udid" content_size large >/dev/null 2>&1; sim shutdown "$udid" >/dev/null 2>&1
        return $rs
    fi
    local st=0
    while IFS='|' read -r size state o args; do
        [ "$size" = "$last_size" ] || { sim ui "$udid" content_size "$size" >/dev/null 2>&1; last_size=$size; }
        token=$(python3 -c 'import secrets; print(secrets.token_hex(6))')
        data=$(sim get_app_container "$udid" "$bundle" data 2>/dev/null)
        dump="$data/Documents/$dump_name"; rm -f "$dump"
        # shellcheck disable=SC2086
        sim launch --terminate-running-process "$udid" "$bundle" $launch_args -kitLayoutToken "$token" \
            -kitLayoutState "$state" -kitLayoutOrientation "$o" $args >/dev/null 2>&1
        wait_for_dump "$dump" "$token" "$shot_timeout" || true
        dir="$out/$name/$size"; mkdir -p "$dir"; png="$dir/$state-$o.png"
        screenshot "$udid" "$png"
        cp "$dump" "$dir/$state-$o.json" 2>/dev/null
        python3 "$KIT_DIR/tools/layout_rules.py" --rules "$rules" --dump "$dump" --state "$state" --orientation "$o" \
            --token "$token" --text-size "$size" --where "$name / $size / $o / $state" || st=1
    done <<< "$shots"
    sim shutdown "$udid" >/dev/null 2>&1
    return $st
}

rm -rf build/layout-logs   # counts below are this run only
mkdir -p "$out" build/layout-logs
pids=() names=() watchers=()
running() { local n=0 q; for q in "${pids[@]+"${pids[@]}"}"; do kill -0 "$q" 2>/dev/null && n=$((n + 1)); done; echo $n; }
for p in "${phones[@]+"${phones[@]}"}"; do
    while [ "$(running)" -ge "$jobs" ]; do sleep 1; done
    log="build/layout-logs/$(echo "$p" | tr ' /()' '____').log"
    rm -f "$log.status"
    # The phone's own exit status goes to a file: bash 3.2's `wait` can lose a long-finished job's status (127).
    ( run_phone "$p" > "$log" 2>&1; echo $? > "$log.status" ) &
    pid=$!
    watch_phone "$pid" "$log" "$p" &
    watchers+=($!); pids+=("$pid"); names+=("$p")
done
st=0
for i in "${!pids[@]}"; do
    wait "${pids[$i]}" 2>/dev/null
    log="build/layout-logs/$(echo "${names[$i]}" | tr ' /()' '____').log"
    grep -E '^(FAIL|WARN) ' "$log" || true
    # No status file: the watchdog killed the phone (its FAIL line is in the log).
    [ "$(cat "$log.status" 2>/dev/null)" = 0 ] || st=1
done
kill "${watchers[@]+"${watchers[@]}"}" 2>/dev/null
passed=$(cat build/layout-logs/*.log 2>/dev/null | grep -c '^PASS ')
failed=$(cat build/layout-logs/*.log 2>/dev/null | grep -c '^FAIL ')
echo "LAYOUT ${passed} passed, ${failed} failed; screens in $out"
[ $st -eq 0 ] && [ "$failed" -eq 0 ]
