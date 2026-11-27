#!/bin/bash
# mac_runner.sh status / set / sync / heartbeat with a fake gh: no network, no launchd.
set -euo pipefail
tool="$(cd "$(dirname "$0")" && pwd)/mac_runner.sh"
fails=0
checks=0
tmp=$(mktemp -d "${TMPDIR:-/tmp}/kit-mac-runner-test.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
ok() { checks=$((checks + 1)); }
fail() { checks=$((checks + 1)); echo "FAIL $1"; fails=$((fails + 1)); }
check() { if eval "$2"; then ok; else fail "$1"; fi; }

# Fake gh: runner lists in $tmp/runners/<owner_repo>.json, variables in $tmp/vars/<owner_repo>,
# every write logged to $tmp/writes. A repo with no runner file answers like a GitHub error.
mkdir -p "$tmp/runners" "$tmp/vars" "$tmp/config"
cat > "$tmp/gh" <<'GH'
#!/bin/bash
set -euo pipefail
key() { echo "${1//\//_}"; }
if [ "$1" = api ]; then
    path=$2; jq_filter=$4
    case "$path" in
        repos/*/actions/runners)
            repo=${path#repos/}; repo=${repo%/actions/runners}
            f="$FAKE/runners/$(key "$repo").json"; [ -f "$f" ] || exit 1
            jq -r "$jq_filter" "$f" ;;
        repos/*/actions/variables/MAC_RUNNER)
            repo=${path#repos/}; repo=${repo%/actions/variables/MAC_RUNNER}
            f="$FAKE/vars/$(key "$repo")"; [ -f "$f" ] || exit 1
            cat "$f" ;;
        *) exit 1 ;;
    esac
elif [ "$1 $2" = "variable set" ]; then
    repo=$5; value=$7
    echo "$value" > "$FAKE/vars/$(key "$repo")"
    echo "$repo=$value" >> "$FAKE/writes"
else
    exit 1
fi
GH
chmod +x "$tmp/gh"
run() { env FAKE="$tmp" KIT_GH="$tmp/gh" KIT_RUNNER_CONFIG_DIR="$tmp/config" KIT_RUNNER_HEARTBEAT_SECONDS=1 "$tool" "$@"; }
runner() { # repo status label
    printf '{"runners":[{"name":"x","status":"%s","labels":[{"name":"self-hosted"},{"name":"%s"}]}]}' "$2" "$3" > "$tmp/runners/${1//\//_}.json"
}

runner o/a online mac
check "status: online runner with the label" '[ "$(run status o/a mac)" = online ]'
check "status: online runner without the label is offline" '[ "$(run status o/a other)" = offline ]'
runner o/a offline mac
check "status: offline runner" '[ "$(run status o/a mac)" = offline ]'
check "status: GitHub error fails" '! run status o/missing mac >/dev/null 2>&1'

run set o/a online > /dev/null
check "set: writes the variable" '[ "$(cat "$tmp/vars/o_a")" = online ]'
: > "$tmp/writes"
run set o/a online > /dev/null
check "set: same value is not written again" '[ ! -s "$tmp/writes" ]'
check "set: rejects other values" '! run set o/a maybe 2>/dev/null'

printf '# comment\no/a mac\no/b mac\no/missing mac\n' > "$tmp/config/repos"
runner o/a online mac; runner o/b offline mac
out=$(run sync 2>&1)
check "sync: online repo set online" '[ "$(cat "$tmp/vars/o_a")" = online ]'
check "sync: offline repo set offline" '[ "$(cat "$tmp/vars/o_b")" = offline ]'
check "sync: a GitHub error leaves the repo alone" '[ ! -f "$tmp/vars/o_missing" ] && [[ $out == *"o/missing: GitHub didn"* ]]'

runner o/b online mac
env FAKE="$tmp" KIT_GH="$tmp/gh" KIT_RUNNER_CONFIG_DIR="$tmp/config" KIT_RUNNER_HEARTBEAT_SECONDS=1 "$tool" heartbeat > "$tmp/hb.log" 2>&1 &
hb=$!
for _ in $(seq 50); do [ "$(cat "$tmp/vars/o_b")" = online ] && break; sleep 0.1; done
check "heartbeat: syncs" '[ "$(cat "$tmp/vars/o_b")" = online ]'
kill -TERM "$hb"; wait "$hb" || true
check "heartbeat: SIGTERM sets every repo offline" '[ "$(cat "$tmp/vars/o_a")" = offline ] && [ "$(cat "$tmp/vars/o_b")" = offline ]'

rm "$tmp/config/repos"
check "sync: missing repos list fails" '! run sync 2>/dev/null'

if [ "$fails" -gt 0 ]; then echo "mac_runner: $fails of $checks checks failed"; exit 1; fi
echo "mac_runner: PASS $checks checks"
