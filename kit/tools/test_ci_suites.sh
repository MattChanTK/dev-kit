#!/bin/bash
# ci_suites.sh: docs-only, one suite, several suites, an unmatched path, no config, release mode.
# Also the git diff (whole branch vs origin/main, rename both paths, PR base) and that run executes only the picked commands.
# Old v1.4.0 names: ci_lanes.sh shim, CI_LANES_* env, "lane" lines, repo-root lanes.conf.
# No network. Bash 3.2 and BSD tools.
set -euo pipefail
tool=$(cd "$(dirname "$0")" && pwd)/ci_suites.sh
fails=0
checks=0
tmp=$(mktemp -d "${TMPDIR:-/tmp}/ci-suites-test.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

ok() { checks=$((checks + 1)); }
fail() { checks=$((checks + 1)); echo "FAIL $1"; fails=$((fails + 1)); }
eq() {
    local got=$1 want=$2 label=$3
    if [ "$got" = "$want" ]; then ok; else fail "$label: want $(printf %q "$want") got $(printf %q "$got")"; fi
}

conf=$tmp/suites.conf
ran=$tmp/ran
cat > "$conf" <<EOF
# sample: specific paths before broad ones. * matches across /.
suite smoke echo smoke >> "$ran"
suite server echo server >> "$ran"
suite web echo web >> "$ran"
path server/* server
path web/* web
path *.md ignore
path docs/* ignore
EOF

plan_files() {
    env -i PATH="$PATH" HOME="${HOME:-/tmp}" TMPDIR="${TMPDIR:-/tmp}" \
        CI_SUITES_CONFIG="$conf" \
        CI_SUITES_FILES="$1" \
        CI_SUITES_EVENT="${2:-}" \
        CI_SUITES_REF="${3:-}" \
        bash "$tool" plan
}

# docs-only: matched ignore paths, smoke still runs.
eq "$(plan_files $'README.md\ndocs/GUIDE.md' pull_request)" "smoke" "docs-only"

# one suite, plus a docs file that must not widen it.
eq "$(plan_files $'server/index.js\nREADME.md' pull_request)" $'smoke\nserver' "single suite"

# nested web path: * matches across /.
eq "$(plan_files $'web/src/App.jsx' pull_request)" $'smoke\nweb' "single suite nested"

# two suites.
eq "$(plan_files $'server/a.js\nweb/b.js' pull_request)" $'smoke\nserver\nweb' "multi suite"

# a name with a space stays one path.
eq "$(plan_files $'server/my file.js' pull_request)" $'smoke\nserver' "path with space"

# unmatched file, and unmatched next to a matched file: every suite.
eq "$(plan_files $'tools/x.sh' pull_request)" $'smoke\nserver\nweb' "unmatched path"
eq "$(plan_files $'server/a.js\ntools/x.sh' pull_request)" $'smoke\nserver\nweb' "unmatched widens"

# no config file: default, even in release mode.
eq "$(env -i PATH="$PATH" HOME="${HOME:-/tmp}" TMPDIR="${TMPDIR:-/tmp}" \
    CI_SUITES_CONFIG="$tmp/missing" CI_SUITES_EVENT=workflow_dispatch \
    bash "$tool" plan)" "default" "no config"

# release mode runs every suite even when the diff is docs.
eq "$(plan_files $'README.md' workflow_dispatch)" $'smoke\nserver\nweb' "release workflow_dispatch"
eq "$(plan_files $'README.md' push 'refs/tags/v1.4.0')" $'smoke\nserver\nweb' "release tag"
eq "$(plan_files $'README.md' push 'refs/heads/main')" $'smoke\nserver\nweb' "release main push"
eq "$(env -i PATH="$PATH" HOME="${HOME:-/tmp}" TMPDIR="${TMPDIR:-/tmp}" \
    CI_SUITES_CONFIG="$conf" CI_SUITES_FILES=README.md CI_SUITES_EVENT=push \
    CI_SUITES_REF=refs/heads/trunk KIT_MAIN_BRANCH=trunk \
    bash "$tool" plan)" $'smoke\nserver\nweb' "release main branch from KIT_MAIN_BRANCH"
# a feature-branch push is not release mode.
eq "$(plan_files $'README.md' push 'refs/heads/feature')" "smoke" "feature push is not release"

# run: only the picked commands, and a later suite still runs after a failure.
: > "$ran"
run_out=$(env -i PATH="$PATH" HOME="${HOME:-/tmp}" TMPDIR="${TMPDIR:-/tmp}" \
    CI_SUITES_CONFIG="$conf" CI_SUITES_FILES=server/index.js CI_SUITES_EVENT=pull_request \
    bash "$tool" run) && run_st=0 || run_st=$?
eq "$run_st" "0" "run single exit"
eq "$(cat "$ran")" $'smoke\nserver' "run single commands"
case "$run_out" in
    *'ci_suites: smoke'*'ci_suites: server'*) ok ;;
    *) fail "run single did not name its suites: $run_out" ;;
esac
case "$run_out" in
    *'ci_suites: web'*) fail "run single ran web" ;;
    *) ok ;;
esac

bad=$tmp/bad.conf
cat > "$bad" <<EOF
suite smoke echo smoke >> "$ran"; exit 1
suite server echo server >> "$ran"
path server/* server
EOF
: > "$ran"
env -i PATH="$PATH" HOME="${HOME:-/tmp}" TMPDIR="${TMPDIR:-/tmp}" \
    CI_SUITES_CONFIG="$bad" CI_SUITES_FILES=server/a.js CI_SUITES_EVENT=pull_request \
    bash "$tool" run >/dev/null && bad_st=0 || bad_st=$?
eq "$bad_st" "1" "run stops nonzero"
eq "$(cat "$ran")" $'smoke\nserver' "run continues after a failure"

# git: no origin runs every suite. A branch with two commits (server, then web) runs both.
# A rename counts the old path and the new path. PR base still uses CI_SUITES_BASE.
g() { git -c user.email=t@example.com -c user.name=t -c init.defaultBranch=main "$@"; }
repo=$tmp/repo
mkdir -p "$repo/server" "$repo/web"
g -C "$repo" init -q
echo '# hi' > "$repo/README.md"
g -C "$repo" add README.md
g -C "$repo" commit -qm docs
base_sha=$(git -C "$repo" rev-parse HEAD)
echo s > "$repo/server/a.js"
g -C "$repo" add server/a.js
g -C "$repo" commit -qm server
echo w > "$repo/web/b.js"
g -C "$repo" add web/b.js
g -C "$repo" commit -qm web

plan_git() {
    (
        cd "$1"
        env -i PATH="$PATH" HOME="${HOME:-/tmp}" TMPDIR="${TMPDIR:-/tmp}" \
            CI_SUITES_CONFIG="$conf" \
            CI_SUITES_EVENT="${2:-}" \
            CI_SUITES_REF="${3:-}" \
            CI_SUITES_BASE="${4:-}" \
            KIT_MAIN_BRANCH="${5:-main}" \
            bash "$tool" plan
    )
}
eq "$(plan_git "$repo")" $'smoke\nserver\nweb' "no origin runs all"
eq "$(plan_git "$repo" pull_request '' "$base_sha")" $'smoke\nserver\nweb' "PR base"
eq "$(plan_git "$repo" pull_request)" $'smoke\nserver\nweb' "PR without base runs all"

track=$tmp/track
g init -q --bare "$tmp/track.git"
mkdir -p "$track/server"
g -C "$track" init -q
g -C "$track" remote add origin "$tmp/track.git"
echo '# hi' > "$track/README.md"
g -C "$track" add README.md
g -C "$track" commit -qm docs
g -C "$track" push -q origin main
echo dirty > "$track/server/dirty.js"
eq "$(plan_git "$track")" $'smoke\nserver' "uncommitted file on main"
rm -f "$track/server/dirty.js"
g -C "$track" checkout -q -b feature
echo s > "$track/server/a.js"
g -C "$track" add server/a.js
g -C "$track" commit -qm server
mkdir -p "$track/web"
echo w > "$track/web/b.js"
g -C "$track" add web/b.js
g -C "$track" commit -qm web
eq "$(plan_git "$track")" $'smoke\nserver\nweb' "two commits on a branch"

mvrepo=$tmp/mv
mkdir -p "$mvrepo/server"
g init -q --bare "$tmp/mv.git"
g -C "$mvrepo" init -q
g -C "$mvrepo" remote add origin "$tmp/mv.git"
echo u > "$mvrepo/server/util.js"
g -C "$mvrepo" add server/util.js
g -C "$mvrepo" commit -qm util
g -C "$mvrepo" push -q origin main
g -C "$mvrepo" checkout -q -b move
mkdir -p "$mvrepo/web"
g -C "$mvrepo" mv server/util.js web/util.js
g -C "$mvrepo" commit -qm move
eq "$(plan_git "$mvrepo")" $'smoke\nserver\nweb' "rename counts both paths"

# a broken config fails closed.
echo 'path nope/* missing' > "$tmp/broken.conf"
if env -i PATH="$PATH" HOME="${HOME:-/tmp}" TMPDIR="${TMPDIR:-/tmp}" \
    CI_SUITES_CONFIG="$tmp/broken.conf" bash "$tool" plan >/dev/null 2>&1; then
    fail "broken config should fail"
else
    ok
fi

# v1.4.0 names, kept for one release.
old=$tmp/old.conf
sed 's/^suite /lane /' "$conf" > "$old"
eq "$(env -i PATH="$PATH" HOME="${HOME:-/tmp}" TMPDIR="${TMPDIR:-/tmp}" \
    CI_LANES_CONFIG="$old" CI_LANES_FILES=server/a.js CI_LANES_EVENT=pull_request \
    bash "$(dirname "$tool")/ci_lanes.sh" plan)" $'smoke\nserver' "old names: shim, CI_LANES_*, lane lines"
eq "$(env -i PATH="$PATH" HOME="${HOME:-/tmp}" TMPDIR="${TMPDIR:-/tmp}" \
    CI_SUITES_CONFIG="$conf" CI_LANES_CONFIG="$tmp/missing" CI_SUITES_FILES=web/a.js CI_SUITES_EVENT=pull_request \
    bash "$tool" plan)" $'smoke\nweb' "new env wins over old"
eq "$(env -i PATH="$PATH" HOME="${HOME:-/tmp}" TMPDIR="${TMPDIR:-/tmp}" \
    CI_LANES_ALL=1 CI_SUITES_CONFIG="$conf" CI_SUITES_FILES=README.md \
    bash "$tool" plan)" $'smoke\nserver\nweb' "CI_LANES_ALL still runs every suite"
oldrepo=$tmp/oldrepo
mkdir -p "$oldrepo"
g -C "$oldrepo" init -q
printf 'lane only echo only\n' > "$oldrepo/lanes.conf"
eq "$(cd "$oldrepo" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" TMPDIR="${TMPDIR:-/tmp}" \
    CI_SUITES_FILES=x CI_SUITES_EVENT=pull_request bash "$tool" plan 2>/dev/null)" "only" "repo-root lanes.conf fallback"
case "$(cd "$oldrepo" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" TMPDIR="${TMPDIR:-/tmp}" \
    CI_SUITES_FILES=x CI_SUITES_EVENT=pull_request bash "$tool" plan 2>&1 >/dev/null)" in
    *'rename it to suites.conf'*) ok ;;
    *) fail "lanes.conf fallback did not warn" ;;
esac
printf 'suite new echo new\n' > "$oldrepo/suites.conf"
eq "$(cd "$oldrepo" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" TMPDIR="${TMPDIR:-/tmp}" \
    CI_SUITES_FILES=x CI_SUITES_EVENT=pull_request bash "$tool" plan 2>&1)" "new" "suites.conf wins over lanes.conf"

[ "$fails" -eq 0 ] && echo "PASS $checks ci suite checks" || { echo "FAIL $fails of $checks ci suite checks"; exit 1; }
