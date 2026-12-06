#!/bin/bash
# setup_mac_runner.sh with a fake gh and fake runner files: no network, no launchd, no real runner.
set -euo pipefail
tool="$(cd "$(dirname "$0")" && pwd)/setup_mac_runner.sh"
fails=0
checks=0
tmp=$(mktemp -d "${TMPDIR:-/tmp}/kit-mac-runner-test.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
ok() { checks=$((checks + 1)); }
fail() { checks=$((checks + 1)); echo "FAIL $1"; fails=$((fails + 1)); }
check() { if eval "$2"; then ok; else fail "$1"; fi; }
key() { echo "${1//\//_}"; }
TOKEN=FAKE-TOKEN-0123456789

# Fake gh. Visibility in $tmp/vis/<owner_repo> (no file = API error). Variables in $tmp/vars/<owner_repo>.
mkdir -p "$tmp/vis" "$tmp/vars" "$tmp/home" "$tmp/runners"
cat > "$tmp/gh" <<'GH'
#!/bin/bash
key() { echo "${1//\//_}"; }
case "$1 $2" in
    "api -X") echo "$FAKE_TOKEN" ;;
    "variable set") echo "$7" > "$FAKE/vars/$(key "$5")" ;;
    "variable delete") rm -f "$FAKE/vars/$(key "$5")" ;;
    api\ repos/*) f="$FAKE/vis/$(key "${2#repos/}")"; [ -f "$f" ] || exit 1; cat "$f" ;;
    *) echo "fake gh: unexpected $*" >&2; exit 1 ;;
esac
GH
chmod +x "$tmp/gh"

# Fake runner tarball: config.sh writes .runner (or logs remove), svc.sh logs.
mkdir -p "$tmp/pkg"
cat > "$tmp/pkg/config.sh" <<'SH'
#!/bin/bash
if [ "$1" = remove ]; then echo remove >> calls; rm -f .runner; exit 0; fi
while [ $# -gt 0 ]; do [ "$1" = --url ] && url=$2; shift; done
printf '{"gitHubUrl": "%s"}' "$url" > .runner
SH
printf '#!/bin/bash\necho "svc $1" >> calls\n' > "$tmp/pkg/svc.sh"
chmod +x "$tmp/pkg/"*.sh
mkdir -p "$tmp/home/actions-runner"
tar -czf "$tmp/home/actions-runner/actions-runner-osx-arm64-9.9.9.tar.gz" -C "$tmp/pkg" config.sh svc.sh

# KIT_DAEMONS_DIR: never read the host's /Library/LaunchDaemons (a Mac with a runner user daemon failed audit).
run() { env HOME="$tmp/home" FAKE="$tmp" FAKE_TOKEN="$TOKEN" KIT_GH="$tmp/gh" KIT_RUNNERS_DIR="$tmp/runners" KIT_DAEMONS_DIR="$tmp/no-daemons" "$tool" "$@"; }
# Stand-in for the host's daemons: a runner daemon for a repo the fake gh doesn't know. run() must ignore it.
mkdir -p "$tmp/host-daemons"; touch "$tmp/host-daemons/dev-kit.actions-runner.host.repo.plist"
export KIT_DAEMONS_DIR="$tmp/host-daemons"
vis() { echo "$2" > "$tmp/vis/$(key "$1")"; }
runner() { # repo: existing runner dir for repo, with fake scripts
    local d="$tmp/runners/${1#*/}"; mkdir -p "$d"; cp "$tmp/pkg/"*.sh "$d/"
    printf '\xef\xbb\xbf{"gitHubUrl": "https://github.com/%s"}' "$1" > "$d/.runner"   # BOM, like the real file
}
out=$tmp/out

# register
vis o/pub public
check "register: public repo refused" '! run register o/pub > "$out" 2>&1'
check "register: refusal says not private" 'grep -q "not private" "$out"'
check "register: public repo gets no dir" '[ ! -e "$tmp/runners/pub" ]'
check "register: public repo gets no variable" '[ ! -e "$tmp/vars/o_pub" ]'
check "register: unknown visibility refused" '! run register o/nope > /dev/null 2>&1'
vis o/priv private
check "register: private repo works" 'run register o/priv > "$out" 2>&1'
check "register: runner configured for the repo" 'grep -q "github.com/o/priv" "$tmp/runners/priv/.runner"'
check "register: service installed and started" 'grep -q "svc install" "$tmp/runners/priv/calls" && grep -q "svc start" "$tmp/runners/priv/calls"'
check "register: variable set to default label" '[ "$(cat "$tmp/vars/o_priv")" = mac ]'
check "register: second time refused" '! run register o/priv > /dev/null 2>&1'
rm -f "$tmp/vars/o_priv"

# enable
check "enable: sets custom label" 'run enable o/priv m1 > /dev/null && [ "$(cat "$tmp/vars/o_priv")" = m1 ]'
vis o/priv2 private
check "enable: no runner dir refused" '! run enable o/priv2 > /dev/null 2>&1'
runner o/pub
check "enable: public repo refused" '! run enable o/pub > /dev/null 2>&1 && [ ! -e "$tmp/vars/o_pub" ]'

# audit
check "audit: public runner fails" '! run audit > "$out" 2>&1'
check "audit: lists private ok" 'grep -q "^ok .*o/priv" "$out"'
check "audit: lists public UNSAFE with fix" 'grep -q "^UNSAFE  o/pub is public.*remove o/pub" "$out"'

# check-here
here() { # origin-url
    rm -rf "$tmp/repo"; git init -q "$tmp/repo"; git -C "$tmp/repo" remote add origin "$1"
    (cd "$tmp/repo" && run check-here)
}
check "check-here: public repo with runner fails (https)" '! here https://github.com/o/pub.git > "$out" 2>&1 && grep -q UNSAFE "$out"'
check "check-here: public repo with runner fails (ssh)" '! here git@github.com:o/pub.git > /dev/null 2>&1'
check "check-here: private repo with runner passes" 'here https://github.com/o/priv > /dev/null 2>&1'
check "check-here: repo without runner passes quietly" '[ -z "$(here https://github.com/o/other 2>&1)" ]'
runner o/gone
check "check-here: unknown visibility warns, passes" 'here https://github.com/o/gone > "$out" 2>&1 && grep -q warning "$out"'

# remove
check "remove: wrong repo refused" '! run remove o/other > /dev/null 2>&1'
echo mac > "$tmp/vars/o_pub"
check "remove: public repo works" 'run remove o/pub > /dev/null 2>&1'
check "remove: unregistered" 'grep -q remove "$tmp/runners/pub/calls" && [ ! -e "$tmp/runners/pub/.runner" ]'
check "remove: variable cleared" '[ ! -e "$tmp/vars/o_pub" ]'
rm -rf "$tmp/runners/gone"
check "audit: host daemons ignored" '! run audit 2>&1 | grep -q host/repo'
check "audit: all private passes" 'run audit > /dev/null 2>&1'
rm -rf "$tmp/runners"/*
check "audit: no runners passes" 'run audit 2>&1 | grep -q "No runners"'

# never prints the token
check "token never printed" '! grep -rq "$TOKEN" "$out"'
all=$( { run register o/pub; run enable o/priv; run remove o/priv; run audit; } 2>&1 || true)
check "token never printed (all commands)" '! grep -q "$TOKEN" <<< "$all"'

# --user: separate runner user as a LaunchDaemon. Fake sudo (drops -u NAME), launchctl, dseditgroup, id.
mkdir -p "$tmp/users/ci-runner" "$tmp/users/boss" "$tmp/daemons"
printf '#!/bin/bash\nif [ "$1" = -u ]; then echo "as $2: $3" >> "$FAKE/sudo-log"; shift 2; else echo "root: $*" >> "$FAKE/sudo-log"; fi\nexec "$@"\n' > "$tmp/sudo"
printf '#!/bin/bash\necho "launchctl $*" >> "$FAKE/launchctl-log"\n' > "$tmp/launchctl"
printf '#!/bin/bash\n[ "$1 $2" = "-o checkmember" ] && grep -qx "$4" "$FAKE/admins"\n' > "$tmp/dseditgroup"
printf '#!/bin/bash\n[ -d "$FAKE/users/$1" ]\n' > "$tmp/id"
chmod +x "$tmp/sudo" "$tmp/launchctl" "$tmp/dseditgroup" "$tmp/id"
echo boss > "$tmp/admins"
urun() { env HOME="$tmp/home" FAKE="$tmp" FAKE_TOKEN="$TOKEN" KIT_GH="$tmp/gh" KIT_RUNNERS_DIR="$tmp/runners" \
    KIT_SUDO="$tmp/sudo" KIT_LAUNCHCTL="$tmp/launchctl" KIT_DSEDITGROUP="$tmp/dseditgroup" KIT_ID="$tmp/id" \
    KIT_DAEMONS_DIR="$tmp/daemons" KIT_USERS_HOME="$tmp/users" \
    KIT_SHARED_LANE_DIR="$tmp/shared/kit-lanes" KIT_SHARED_LOG_DIR="$tmp/shared/kit-qa-logs" \
    KIT_SHARED_OWNER_UID="${SHARED_OWNER:-$(id -u)}" "$tool" "$@"; }
plist=$tmp/daemons/dev-kit.actions-runner.o.priv.plist
udir=$tmp/users/ci-runner/actions-runners/priv
vis o/priv private
rm -f "$tmp/vars/o_priv"
check "user: admin refused" '! urun register o/priv --user boss > "$out" 2>&1 && grep -q "administrator" "$out" && [ ! -e "$plist" ]'
check "user: missing user refused with how-to" '! urun register o/priv --user nobody-here > "$out" 2>&1 && grep -q "Users & Groups" "$out"'
check "user: yourself refused" '! urun register o/priv --user "$(id -un)" > /dev/null 2>&1'
check "user: root refused" '! urun register o/priv --user root > /dev/null 2>&1'
check "user: odd name refused" '! urun register o/priv --user "a b" > /dev/null 2>&1'
check "user: public repo refused" '! urun register o/pub --user ci-runner > /dev/null 2>&1 && [ ! -e "$tmp/daemons/dev-kit.actions-runner.o.pub.plist" ]'
check "user: register works" 'urun register o/priv m2 --user ci-runner > "$out" 2>&1'
check "user: runner configured in the user home" 'grep -q "github.com/o/priv" "$udir/.runner"'
check "user: runner files written as the runner user" 'grep -q "as ci-runner: tar" "$tmp/sudo-log" && grep -q "as ci-runner: /bin/bash" "$tmp/sudo-log"'
check "user: daemon runs as the user, low priority" 'grep -q "<key>UserName</key><string>ci-runner</string>" "$plist" && grep -q "<key>Nice</key><integer>10</integer>" "$plist" && grep -q "Background" "$plist" && grep -q "$udir/run.sh" "$plist"'
check "user: daemon loaded" 'grep -q "launchctl bootstrap system $plist" "$tmp/launchctl-log"'
check "user: no per-user svc.sh" '! grep -q svc "$udir/calls" 2>/dev/null'
check "user: workspace wipe hook" 'grep -q "ACTIONS_RUNNER_HOOK_JOB_COMPLETED=$udir/kit-wipe-work.sh" "$udir/.env" && grep -q "! -name _tool" "$udir/kit-wipe-work.sh"'
check "user: variable set" '[ "$(cat "$tmp/vars/o_priv")" = m2 ]'
check "user: token not on disk" '! grep -rq "$TOKEN" "$tmp/daemons" "$udir/.env" "$udir/kit-wipe-work.sh"'
check "user: home advice printed, home untouched" 'grep -q "chmod 700" "$out" && ! grep -q "$tmp/home" "$tmp/sudo-log"'
mode() { python3 -c 'import os,stat,sys; print(oct(stat.S_IMODE(os.stat(sys.argv[1]).st_mode))[2:])' "$1"; }
check "user: shared lane and log folders 1777" '[ "$(mode "$tmp/shared/kit-lanes")" = 1777 ] && [ "$(mode "$tmp/shared/kit-qa-logs")" = 1777 ]'
check "user: runner logs to its shared log folder" 'grep -q "^KIT_QA_LOG_DIR=$tmp/shared/kit-qa-logs/ci-runner$" "$udir/.env" && [ -d "$tmp/shared/kit-qa-logs/ci-runner" ]'
check "user: share-lanes again keeps one env line" 'urun share-lanes o/priv --user ci-runner > /dev/null 2>&1 && [ "$(grep -c "^KIT_QA_LOG_DIR=" "$udir/.env")" = 1 ]'
check "user: share-lanes restarts the daemon" 'grep -q "launchctl kickstart -k system/dev-kit.actions-runner.o.priv" "$tmp/launchctl-log"'
check "user: share-lanes without a runner refused" '! urun share-lanes o/priv2 --user ci-runner > /dev/null 2>&1'
check "user: share-lanes for an admin refused" '! urun share-lanes o/priv --user boss > /dev/null 2>&1'
rm -rf "$tmp/shared/kit-qa-logs/ci-runner"; ln -s "$tmp/home" "$tmp/shared/kit-qa-logs/ci-runner"
check "user: share-lanes refuses a planted log link" '! urun share-lanes o/priv --user ci-runner > /dev/null 2>&1'
rm -f "$tmp/shared/kit-qa-logs/ci-runner"
check "user: share-lanes refuses a shared folder owned by someone else" '! SHARED_OWNER=4242 urun share-lanes o/priv --user ci-runner > "$out" 2>&1 && grep -q "not owned by root" "$out"'
check "user: second register refused" '! urun register o/priv --user ci-runner > /dev/null 2>&1'
check "user: audit lists daemon ok" 'urun audit > "$out" 2>&1; grep -q "^ok .*o/priv (runner user daemon" "$out"'
check "user: --user with audit refused" '! urun audit --user ci-runner > /dev/null 2>&1'
check "user: remove works" 'urun remove o/priv --user ci-runner > "$out" 2>&1'
check "user: daemon stopped and gone" 'grep -q "launchctl bootout system/dev-kit.actions-runner.o.priv" "$tmp/launchctl-log" && [ ! -e "$plist" ]'
check "user: unregistered, variable cleared, user kept" 'grep -q remove "$udir/calls" && [ ! -e "$tmp/vars/o_priv" ] && [ -d "$tmp/users/ci-runner" ]'
check "user: remove again refused" '! urun remove o/priv --user ci-runner > /dev/null 2>&1'
check "user: token never printed" '! grep -q "$TOKEN" "$out"'

if [ "$fails" -gt 0 ]; then echo "FAIL $fails of $checks setup_mac_runner.sh checks"; exit 1; fi
echo "PASS $checks setup_mac_runner.sh checks"
