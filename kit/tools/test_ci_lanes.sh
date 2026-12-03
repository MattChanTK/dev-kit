#!/bin/bash
# ci_lanes.sh: docs-only, one lane, several lanes, an unmatched path, no config, release mode.
# Also the git diff (previous commit and PR base) and that run executes only the picked commands.
# No network. Bash 3.2 and BSD tools.
set -euo pipefail
tool=$(cd "$(dirname "$0")" && pwd)/ci_lanes.sh
fails=0
checks=0
tmp=$(mktemp -d "${TMPDIR:-/tmp}/ci-lanes-test.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

ok() { checks=$((checks + 1)); }
fail() { checks=$((checks + 1)); echo "FAIL $1"; fails=$((fails + 1)); }
eq() {
    local got=$1 want=$2 label=$3
    if [ "$got" = "$want" ]; then ok; else fail "$label: want $(printf %q "$want") got $(printf %q "$got")"; fi
}

conf=$tmp/lanes.conf
ran=$tmp/ran
cat > "$conf" <<EOF
# sample: specific paths before broad ones. * matches across /.
lane smoke echo smoke >> "$ran"
lane server echo server >> "$ran"
lane web echo web >> "$ran"
path server/* server
path web/* web
path *.md ignore
path docs/* ignore
EOF

plan_files() {
    env -i PATH="$PATH" HOME="${HOME:-/tmp}" TMPDIR="${TMPDIR:-/tmp}" \
        CI_LANES_CONFIG="$conf" \
        CI_LANES_FILES="$1" \
        CI_LANES_EVENT="${2:-}" \
        CI_LANES_REF="${3:-}" \
        bash "$tool" plan
}

# docs-only: matched ignore paths, smoke still runs.
eq "$(plan_files $'README.md\ndocs/GUIDE.md' pull_request)" "smoke" "docs-only"

# one lane, plus a docs file that must not widen it.
eq "$(plan_files $'server/index.js\nREADME.md' pull_request)" $'smoke\nserver' "single lane"

# nested web path: * matches across /.
eq "$(plan_files $'web/src/App.jsx' pull_request)" $'smoke\nweb' "single lane nested"

# two lanes.
eq "$(plan_files $'server/a.js\nweb/b.js' pull_request)" $'smoke\nserver\nweb' "multi lane"

# a name with a space stays one path.
eq "$(plan_files $'server/my file.js' pull_request)" $'smoke\nserver' "path with space"

# unmatched file, and unmatched next to a matched file: every lane.
eq "$(plan_files $'tools/x.sh' pull_request)" $'smoke\nserver\nweb' "unmatched path"
eq "$(plan_files $'server/a.js\ntools/x.sh' pull_request)" $'smoke\nserver\nweb' "unmatched widens"

# no config file: default, even in release mode.
eq "$(env -i PATH="$PATH" HOME="${HOME:-/tmp}" TMPDIR="${TMPDIR:-/tmp}" \
    CI_LANES_CONFIG="$tmp/missing" CI_LANES_EVENT=workflow_dispatch \
    bash "$tool" plan)" "default" "no config"

# release mode runs every lane even when the diff is docs.
eq "$(plan_files $'README.md' workflow_dispatch)" $'smoke\nserver\nweb' "release workflow_dispatch"
eq "$(plan_files $'README.md' push 'refs/tags/v1.4.0')" $'smoke\nserver\nweb' "release tag"
eq "$(plan_files $'README.md' push 'refs/heads/main')" $'smoke\nserver\nweb' "release main push"
eq "$(env -i PATH="$PATH" HOME="${HOME:-/tmp}" TMPDIR="${TMPDIR:-/tmp}" \
    CI_LANES_CONFIG="$conf" CI_LANES_FILES=README.md CI_LANES_EVENT=push \
    CI_LANES_REF=refs/heads/trunk KIT_MAIN_BRANCH=trunk \
    bash "$tool" plan)" $'smoke\nserver\nweb' "release main branch from KIT_MAIN_BRANCH"
# a feature-branch push is not release mode.
eq "$(plan_files $'README.md' push 'refs/heads/feature')" "smoke" "feature push is not release"

# run: only the picked commands, and a later lane still runs after a failure.
: > "$ran"
run_out=$(env -i PATH="$PATH" HOME="${HOME:-/tmp}" TMPDIR="${TMPDIR:-/tmp}" \
    CI_LANES_CONFIG="$conf" CI_LANES_FILES=server/index.js CI_LANES_EVENT=pull_request \
    bash "$tool" run) && run_st=0 || run_st=$?
eq "$run_st" "0" "run single exit"
eq "$(cat "$ran")" $'smoke\nserver' "run single commands"
case "$run_out" in
    *'ci_lanes: smoke'*'ci_lanes: server'*) ok ;;
    *) fail "run single did not name its lanes: $run_out" ;;
esac
case "$run_out" in
    *'ci_lanes: web'*) fail "run single ran web" ;;
    *) ok ;;
esac

bad=$tmp/bad.conf
cat > "$bad" <<EOF
lane smoke echo smoke >> "$ran"; exit 1
lane server echo server >> "$ran"
path server/* server
EOF
: > "$ran"
env -i PATH="$PATH" HOME="${HOME:-/tmp}" TMPDIR="${TMPDIR:-/tmp}" \
    CI_LANES_CONFIG="$bad" CI_LANES_FILES=server/a.js CI_LANES_EVENT=pull_request \
    bash "$tool" run >/dev/null && bad_st=0 || bad_st=$?
eq "$bad_st" "1" "run stops nonzero"
eq "$(cat "$ran")" $'smoke\nserver' "run continues after a failure"

# git: previous commit, and a PR base that covers more than the last commit.
repo=$tmp/repo
mkdir -p "$repo/server" "$repo/web"
git -C "$repo" -c init.defaultBranch=main init -q
git -C "$repo" config user.email t@example.com
git -C "$repo" config user.name t
echo '# hi' > "$repo/README.md"
git -C "$repo" add README.md
git -C "$repo" commit -qm docs
base_sha=$(git -C "$repo" rev-parse HEAD)
echo s > "$repo/server/a.js"
git -C "$repo" add server/a.js
git -C "$repo" commit -qm server
echo w > "$repo/web/b.js"
git -C "$repo" add web/b.js
git -C "$repo" commit -qm web

plan_git() {
    (
        cd "$1"
        env -i PATH="$PATH" HOME="${HOME:-/tmp}" TMPDIR="${TMPDIR:-/tmp}" \
            CI_LANES_CONFIG="$conf" \
            CI_LANES_EVENT="${2:-}" \
            CI_LANES_REF="${3:-}" \
            CI_LANES_BASE="${4:-}" \
            bash "$tool" plan
    )
}
eq "$(plan_git "$repo")" $'smoke\nweb' "previous commit"
eq "$(plan_git "$repo" pull_request '' "$base_sha")" $'smoke\nserver\nweb' "PR base"
# no PR base must not look like the previous commit (that would be web only).
eq "$(plan_git "$repo" pull_request)" $'smoke\nserver\nweb' "PR without base runs all"

# a broken config fails closed.
echo 'path nope/* missing' > "$tmp/broken.conf"
if env -i PATH="$PATH" HOME="${HOME:-/tmp}" TMPDIR="${TMPDIR:-/tmp}" \
    CI_LANES_CONFIG="$tmp/broken.conf" bash "$tool" plan >/dev/null 2>&1; then
    fail "broken config should fail"
else
    ok
fi

[ "$fails" -eq 0 ] && echo "PASS $checks ci lane checks" || { echo "FAIL $fails of $checks ci lane checks"; exit 1; }
