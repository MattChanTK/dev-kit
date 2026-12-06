#!/bin/bash
# Self-hosted Mac runner for a PRIVATE repo (personal accounts have no shared runners, so one per repo).
#   kit/ops/setup_mac_runner.sh register owner/repo [label]   # install runner (launchd service) + set repo variable KIT_MAC_RUNNER
#   kit/ops/setup_mac_runner.sh enable owner/repo [label]     # repo already has a runner here: only set KIT_MAC_RUNNER
#   kit/ops/setup_mac_runner.sh remove owner/repo             # stop, unregister, clear KIT_MAC_RUNNER (any visibility)
#   kit/ops/setup_mac_runner.sh audit                         # every runner on this machine; exit 1 if any repo is not private
#   kit/ops/setup_mac_runner.sh check-here                    # same as kit/tools/runner_guard.sh: exit 1 if this checkout's repo has a runner and is not private
#   Add --user NAME to register/remove: the runner runs as that separate, non-admin macOS user (a LaunchDaemon,
#   low priority), in /Users/NAME/actions-runners/<repo>, and wipes its job workspace after every job. Needs sudo.
#   Make the user first (System Settings > Users & Groups, Standard). Recommended when the Mac holds keys.
#   kit/ops/setup_mac_runner.sh share-lanes owner/repo --user NAME   # runner already there: one run queue and
#   dashboard for every user (/Users/Shared/kit-lanes, /Users/Shared/kit-qa-logs/NAME); register --user does it too
# Label defaults to mac. Kit workflow templates use the runner only when the repo is private and KIT_MAC_RUNNER is set.
# Never on a public repo: a fork PR can change the workflow and run code on this machine. Before making a repo
# public, run `remove`. Never prints tokens.
set -euo pipefail
source "$(cd "$(dirname "$0")/.." && pwd)/tools/runner_guard.sh"   # gh, runners_dir, visibility, runner_repo, check_here
usage() { sed -n '3,12p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }

require_private() { # repo
    local vis
    vis=$(visibility "$1")
    [ "$vis" = private ] && return 0
    echo "setup_mac_runner.sh: $1 is $vis, not private. Refusing: on a public repo any fork PR could run code on this machine." >&2
    return 1
}

set_variable() {    # repo label
    "$gh" variable set KIT_MAC_RUNNER --repo "$1" --body "$2" >/dev/null
    echo "Set KIT_MAC_RUNNER=$2 on $1: kit workflows now run on this runner."
}

# --- separate runner user (LaunchDaemon) ---
sudo_cmd=${KIT_SUDO:-sudo}
launchctl_cmd=${KIT_LAUNCHCTL:-launchctl}
dsedit_cmd=${KIT_DSEDITGROUP:-dseditgroup}
daemons_dir=${KIT_DAEMONS_DIR:-/Library/LaunchDaemons}
users_home=${KIT_USERS_HOME:-/Users}
daemon_prefix=dev-kit.actions-runner

shared_lanes=${KIT_SHARED_LANE_DIR:-/Users/Shared/kit-lanes}
shared_logs=${KIT_SHARED_LOG_DIR:-/Users/Shared/kit-qa-logs}

share_lanes() {     # repo user: shared lane + log folders (root, 1777), the user's log folder, runner env, restart
    local repo=$1 u=$2 d dir label
    for d in "$shared_lanes" "$shared_logs"; do
        [ ! -L "$d" ] || { echo "setup_mac_runner.sh: $d is a link; refusing (remove it first)" >&2; return 1; }
        "$sudo_cmd" mkdir -p "$d"
        "$sudo_cmd" chown root "$d" 2>/dev/null || true
        [ "$(python3 -I -c 'import os,sys; print(os.lstat(sys.argv[1]).st_uid)' "$d")" = "${KIT_SHARED_OWNER_UID:-0}" ] || {
            echo "setup_mac_runner.sh: $d is not owned by root; refusing (fix or remove it first)" >&2; return 1; }
        "$sudo_cmd" chmod 1777 "$d"
    done
    [ ! -L "$shared_logs/$u" ] || { echo "setup_mac_runner.sh: $shared_logs/$u is a link; refusing" >&2; return 1; }
    "$sudo_cmd" -u "$u" mkdir -p "$shared_logs/$u"
    "$sudo_cmd" -u "$u" chmod 755 "$shared_logs/$u"
    dir=$(user_runner_dir "$u" "$repo"); label=$(daemon_label "$repo")
    "$sudo_cmd" -u "$u" /bin/bash -c 'cd "$1" && { grep -q "^KIT_QA_LOG_DIR=" .env 2>/dev/null || printf "KIT_QA_LOG_DIR=%s\n" "$2" >> .env; }' _ "$dir" "$shared_logs/$u"
    if [ -e "$daemons_dir/$label.plist" ]; then
        "$sudo_cmd" "$launchctl_cmd" kickstart -k "system/$label" >/dev/null 2>&1 || true
    fi
    echo "One run queue for every user: $shared_lanes. $u logs to $shared_logs/$u. Your QA dashboard shows them after kit v1.7.1+ (reinstall it: python3 kit/ops/qa_dashboard.py --install-launchagent)."
}

daemon_label() { local r=$1; echo "$daemon_prefix.${r%%/*}.${r#*/}"; }   # owner/repo -> dev-kit.actions-runner.owner.repo
user_runner_dir() { echo "$users_home/$1/actions-runners/${2#*/}"; }      # user repo

require_runner_user() {   # user: exists, is not you, root or an admin
    local u=$1
    [[ "$u" =~ ^[a-z_][a-z0-9_-]*$ ]] || { echo "setup_mac_runner.sh: '$u' is not a plain macOS short user name" >&2; return 1; }
    [ "$u" != root ] && [ "$u" != "$(id -un)" ] || { echo "setup_mac_runner.sh: the runner user must be a separate account, not $u" >&2; return 1; }
    "${KIT_ID:-id}" "$u" >/dev/null 2>&1 || { echo "setup_mac_runner.sh: no user $u. Make it first: System Settings > Users & Groups > Add User, account type Standard (or: sudo sysadminctl -addUser $u)." >&2; return 1; }
    if "$dsedit_cmd" -o checkmember -m "$u" admin >/dev/null 2>&1; then
        echo "setup_mac_runner.sh: $u is an administrator. Refusing: the runner user must be Standard (not admin)." >&2; return 1
    fi
    return 0
}

home_advice() {   # print, never change, the owner's home permissions
    local mode
    mode=$(stat -f '%Lp' "$HOME" 2>/dev/null || stat -c '%a' "$HOME" 2>/dev/null || echo "")
    case "$mode" in
        700|750|710) ;;
        *) echo "Advice: your home ($HOME) is mode ${mode:-unknown}, so other users can list it and read files in ~/Projects."
           echo "        Run this yourself to keep the runner user out: chmod 700 \"$HOME\"" ;;
    esac
}

write_daemon() {  # repo user dir
    local repo=$1 u=$2 dir=$3 label plist tmpf
    label=$(daemon_label "$repo"); plist="$daemons_dir/$label.plist"
    tmpf=$(mktemp "${TMPDIR:-/tmp}/kit-runner-plist.XXXXXX")
    cat > "$tmpf" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$label</string>
  <key>UserName</key><string>$u</string>
  <key>ProgramArguments</key><array><string>$dir/run.sh</string></array>
  <key>WorkingDirectory</key><string>$dir</string>
  <key>EnvironmentVariables</key><dict>
    <key>HOME</key><string>$users_home/$u</string>
    <key>PATH</key><string>/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
  </dict>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>Nice</key><integer>10</integer>
  <key>ProcessType</key><string>Background</string>
  <key>LowPriorityIO</key><true/>
  <key>StandardOutPath</key><string>$dir/_diag/launchd.log</string>
  <key>StandardErrorPath</key><string>$dir/_diag/launchd.log</string>
</dict>
</plist>
PLIST
    "$sudo_cmd" install -m 644 "$tmpf" "$plist"
    rm -f "$tmpf"
    "$sudo_cmd" "$launchctl_cmd" bootout "system/$label" >/dev/null 2>&1 || true
    "$sudo_cmd" "$launchctl_cmd" bootstrap system "$plist"
}

register_user() {   # repo label user
    local repo=$1 label=$2 u=$3 dir tarball token
    require_private "$repo"
    require_runner_user "$u"
    dir=$(user_runner_dir "$u" "$repo")
    [ ! -e "$daemons_dir/$(daemon_label "$repo").plist" ] || { echo "setup_mac_runner.sh: $repo already has a runner daemon; remove it first" >&2; return 1; }
    tarball=$(ls -t "$HOME"/actions-runner*/actions-runner-osx-arm64-*.tar.gz "$runners_dir"/*/actions-runner-osx-arm64-*.tar.gz 2>/dev/null | head -1 || true)
    if [ -z "$tarball" ]; then
        mkdir -p "$HOME/actions-runner"
        "$gh" release download --repo actions/runner --pattern 'actions-runner-osx-arm64-*.tar.gz' --dir "$HOME/actions-runner"
        tarball=$(ls "$HOME"/actions-runner/actions-runner-osx-arm64-*.tar.gz | head -1)
    fi
    # Everything in the runner's folder belongs to the runner user; the tarball is read through stdin.
    "$sudo_cmd" -u "$u" mkdir -p "$dir/_diag"
    "$sudo_cmd" -u "$u" tar -xzf - -C "$dir" < "$tarball"
    token=$("$gh" api -X POST "repos/$repo/actions/runners/registration-token" --jq .token)
    "$sudo_cmd" -u "$u" /bin/bash -c 'cd "$1" && ./config.sh --unattended --url "https://github.com/$2" --token "$3" --name "$4" --labels "$5" --replace >/dev/null' \
        _ "$dir" "$repo" "$token" "$label-$(hostname -s)" "$label"
    token=
    # Wipe the job workspace after every job (keeps the _tool cache). Runner reads .env in its folder.
    "$sudo_cmd" -u "$u" /bin/bash -c 'cd "$1" && printf "%s\n" "#!/bin/bash" "# dev-kit: wipe the job workspace after every job; keep the tool cache." "find \"$1/_work\" -mindepth 1 -maxdepth 1 ! -name _tool -exec rm -rf {} + 2>/dev/null || true" > kit-wipe-work.sh && chmod 700 kit-wipe-work.sh && printf "ACTIONS_RUNNER_HOOK_JOB_COMPLETED=%s\n" "$1/kit-wipe-work.sh" >> .env' _ "$dir"
    write_daemon "$repo" "$u" "$dir"
    share_lanes "$repo" "$u"
    echo "Runner for $repo (label $label) installed in $dir as user $u, running as a low-priority LaunchDaemon."
    set_variable "$repo" "$label"
    home_advice
}

remove_user() {     # repo user
    local repo=$1 u=$2 dir label token
    [[ "$u" =~ ^[a-z_][a-z0-9_-]*$ ]] || { echo "setup_mac_runner.sh: '$u' is not a plain macOS short user name" >&2; return 1; }
    dir=$(user_runner_dir "$u" "$repo"); label=$(daemon_label "$repo")
    [ -e "$daemons_dir/$label.plist" ] || { echo "setup_mac_runner.sh: no runner daemon for $repo ($daemons_dir/$label.plist)" >&2; return 1; }
    "$sudo_cmd" "$launchctl_cmd" bootout "system/$label" >/dev/null 2>&1 || true
    "$sudo_cmd" rm -f "$daemons_dir/$label.plist"
    token=$("$gh" api -X POST "repos/$repo/actions/runners/remove-token" --jq .token)
    "$sudo_cmd" -u "$u" /bin/bash -c 'cd "$1" && ./config.sh remove --token "$2" >/dev/null' _ "$dir" "$token" || true
    "$gh" variable delete KIT_MAC_RUNNER --repo "$repo" >/dev/null 2>&1 || true
    echo "Runner for $repo stopped and unregistered; KIT_MAC_RUNNER cleared. The user $u and $dir are kept: delete them yourself when done."
}

daemon_repos() {   # owner/repo for each kit runner daemon
    local f b
    for f in "$daemons_dir/$daemon_prefix".*.plist; do
        [ -e "$f" ] || continue
        b=$(basename "$f" .plist); b=${b#"$daemon_prefix".}
        echo "${b%%.*}/${b#*.}"
    done
}

register() {        # repo label
    local repo=$1 label=$2 dir tarball token
    require_private "$repo"
    dir=$(runner_dir "$repo")
    [ ! -e "$dir/.runner" ] || { echo "setup_mac_runner.sh: $dir is already configured; use enable" >&2; return 1; }
    mkdir -p "$dir"
    tarball=$(ls -t "$HOME"/actions-runner*/actions-runner-osx-arm64-*.tar.gz "$runners_dir"/*/actions-runner-osx-arm64-*.tar.gz 2>/dev/null | head -1 || true)
    if [ -z "$tarball" ]; then
        "$gh" release download --repo actions/runner --pattern 'actions-runner-osx-arm64-*.tar.gz' --dir "$dir"
        tarball=$(ls "$dir"/actions-runner-osx-arm64-*.tar.gz | head -1)
    fi
    tar -xzf "$tarball" -C "$dir"
    token=$("$gh" api -X POST "repos/$repo/actions/runners/registration-token" --jq .token)
    (cd "$dir" && ./config.sh --unattended --url "https://github.com/$repo" --token "$token" \
        --name "$label-$(hostname -s)" --labels "$label" --replace >/dev/null)
    (cd "$dir" && ./svc.sh install >/dev/null && ./svc.sh start >/dev/null)
    # svc.sh start can load the agent without running it; kickstart makes it listen now.
    if [ -f "$dir/.service" ] && command -v launchctl >/dev/null; then
        launchctl kickstart "gui/$(id -u)/$(basename "$(cat "$dir/.service")" .plist)"
    fi
    echo "Runner for $repo (label $label) installed in $dir and started."
    set_variable "$repo" "$label"
}

enable() {          # repo label
    local repo=$1 label=$2
    require_private "$repo"
    [ "$(runner_repo "$(runner_dir "$repo")")" = "$repo" ] || {
        echo "setup_mac_runner.sh: no runner for $repo in $(runner_dir "$repo"); use register" >&2; return 1; }
    set_variable "$repo" "$label"
}

remove() {          # repo
    local repo=$1 dir token
    dir=$(runner_dir "$repo")
    [ "$(runner_repo "$dir")" = "$repo" ] || { echo "setup_mac_runner.sh: no runner for $repo in $dir" >&2; return 1; }
    (cd "$dir" && { ./svc.sh stop >/dev/null 2>&1 || true; ./svc.sh uninstall >/dev/null 2>&1 || true; })
    token=$("$gh" api -X POST "repos/$repo/actions/runners/remove-token" --jq .token)
    (cd "$dir" && ./config.sh remove --token "$token" >/dev/null)
    "$gh" variable delete KIT_MAC_RUNNER --repo "$repo" >/dev/null 2>&1 || true
    echo "Runner for $repo stopped and unregistered; KIT_MAC_RUNNER cleared. Delete $dir when done."
}

audit() {
    local dir repo vis bad=0 found=0
    for dir in "$runners_dir"/*/; do
        [ -d "$dir" ] || continue
        dir=${dir%/}
        repo=$(runner_repo "$dir")
        [ -n "$repo" ] || continue
        found=1
        vis=$(visibility "$repo")
        if [ "$vis" = private ]; then echo "ok      $repo ($dir)"; else unsafe_line "$repo" "$vis" "$dir"; bad=1; fi
    done
    while read -r repo; do
        [ -n "$repo" ] || continue
        found=1
        vis=$(visibility "$repo")
        if [ "$vis" = private ]; then echo "ok      $repo (runner user daemon $(daemon_label "$repo"))"
        else echo "UNSAFE  $repo is $vis but has a runner user daemon: kit/ops/setup_mac_runner.sh remove $repo --user <name>"; bad=1; fi
    done <<< "$(daemon_repos)"
    [ "$found" = 1 ] || echo "No runners in $runners_dir or $daemons_dir."
    return "$bad"
}

run_user=
args=()
while [ $# -gt 0 ]; do
    case "$1" in
        --user) [ $# -ge 2 ] || usage; run_user=$2; shift 2 ;;
        --user=*) run_user=${1#--user=}; shift ;;
        *) args+=("$1"); shift ;;
    esac
done
set -- ${args[@]+"${args[@]}"}
if [ -n "$run_user" ]; then
    case "${1:-}" in
        register) [ $# -ge 2 ] && [ $# -le 3 ] || usage; register_user "$2" "${3:-mac}" "$run_user" ;;
        remove) [ $# -eq 2 ] || usage; remove_user "$2" "$run_user" ;;
        share-lanes) [ $# -eq 2 ] || usage; require_runner_user "$run_user"
            [ -e "$(user_runner_dir "$run_user" "$2")/.runner" ] || [ -e "$daemons_dir/$(daemon_label "$2").plist" ] || {
                echo "setup_mac_runner.sh: no runner for $2 as $run_user; use register --user" >&2; exit 1; }
            share_lanes "$2" "$run_user" ;;
        *) echo "setup_mac_runner.sh: --user goes with register, remove or share-lanes" >&2; usage ;;
    esac
    exit $?
fi
case "${1:-}" in
    register) [ $# -ge 2 ] && [ $# -le 3 ] || usage; register "$2" "${3:-mac}" ;;
    enable) [ $# -ge 2 ] && [ $# -le 3 ] || usage; enable "$2" "${3:-mac}" ;;
    remove) [ $# -eq 2 ] || usage; remove "$2" ;;
    audit) [ $# -eq 1 ] || usage; audit ;;
    check-here) [ $# -eq 1 ] || usage; check_here ;;
    *) usage ;;
esac
