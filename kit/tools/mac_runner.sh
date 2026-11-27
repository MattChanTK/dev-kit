#!/bin/bash
# Self-hosted Mac runner first, GitHub-hosted fallback. Workflows pick runs-on from the repo
# variable MAC_RUNNER: unset or "online" = your Mac, "offline" = GitHub-hosted. This tool keeps
# that variable true, from the Mac, with your gh login (listing runners needs repo admin, which
# the workflow token never has). Machine-wide: repos in ~/.config/kit-mac-runner/repos,
# one "owner/repo label" per line.
#   kit/tools/mac_runner.sh status owner/repo label   # online or offline (asks GitHub)
#   kit/tools/mac_runner.sh set owner/repo online|offline
#   kit/tools/mac_runner.sh sync                      # set each listed repo from its runner's status
#   kit/tools/mac_runner.sh heartbeat                 # sync every KIT_RUNNER_HEARTBEAT_SECONDS (60);
#                                                     # on SIGTERM (shutdown, logout) set all offline
#   kit/tools/mac_runner.sh install-launchagent       # run heartbeat at login (com.kit.mac-runner)
#   kit/tools/mac_runner.sh register owner/repo label # new runner in ~/actions-runners/<repo>, as a
#                                                     # launchd service, and add it to the repos list
# Limit: a Mac that sleeps or crashes can't say so; its jobs wait until it's back, or run
# `set owner/repo offline` from anywhere with gh. Never prints tokens or runner names.
set -euo pipefail
gh=${KIT_GH:-gh}
config_dir=${KIT_RUNNER_CONFIG_DIR:-$HOME/.config/kit-mac-runner}
repos_file="$config_dir/repos"
interval=${KIT_RUNNER_HEARTBEAT_SECONDS:-60}
variable=MAC_RUNNER
usage() { sed -n '7,15p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }

runner_status() {   # repo label -> online|offline; exit 1 if GitHub can't be asked
    local count
    count=$("$gh" api "repos/$1/actions/runners" --jq \
        "[.runners[] | select(.status == \"online\") | select(any(.labels[]; .name == \"$2\"))] | length") || return 1
    [ "$count" -gt 0 ] && echo online || echo offline
}

current_value() {   # repo -> the variable's value, empty if unset
    "$gh" api "repos/$1/actions/variables/$variable" --jq .value 2>/dev/null || true
}

set_value() {       # repo value; writes only on change
    case "$2" in online|offline) ;; *) echo "mac_runner.sh: want online or offline, got '$2'" >&2; return 2 ;; esac
    [ "$(current_value "$1")" = "$2" ] && return 0
    "$gh" variable set "$variable" --repo "$1" --body "$2" >/dev/null
    echo "$1: $variable=$2"
}

each_repo() {       # calls "$@" repo label for each listed repo
    [ -f "$repos_file" ] || { echo "mac_runner.sh: no $repos_file (add 'owner/repo label' lines)" >&2; return 1; }
    local repo label
    while read -r repo label _; do
        [ -n "${repo:-}" ] && [ "${repo:0:1}" != "#" ] || continue
        [ -n "${label:-}" ] || { echo "mac_runner.sh: $repo has no label in $repos_file" >&2; continue; }
        "$@" "$repo" "$label" || echo "mac_runner.sh: $repo: GitHub didn't answer; left as is" >&2
    done < "$repos_file"
}

sync_one() { local s; s=$(runner_status "$1" "$2") && set_value "$1" "$s"; }
offline_one() { set_value "$1" offline; }

heartbeat() {
    trap 'each_repo offline_one || true; exit 0' TERM INT
    while true; do
        each_repo sync_one || true
        sleep "$interval" & wait $!
    done
}

install_launchagent() {
    local label=com.kit.mac-runner plist="$HOME/Library/LaunchAgents/com.kit.mac-runner.plist"
    local tool log_dir="$config_dir/logs"
    tool=$(cd "$(dirname "$0")" && pwd)/$(basename "$0")
    mkdir -p "$log_dir" "$(dirname "$plist")"
    # A copy outside any checkout, so a worktree cleanup can't delete what launchd runs.
    cp "$tool" "$config_dir/mac_runner.sh"
    chmod 755 "$config_dir/mac_runner.sh"
    cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key><array><string>/bin/bash</string><string>$config_dir/mac_runner.sh</string><string>heartbeat</string></array>
  <key>EnvironmentVariables</key><dict><key>PATH</key><string>$(dirname "$(command -v "$gh")"):/usr/bin:/bin:/usr/sbin:/sbin</string></dict>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>StandardOutPath</key><string>$log_dir/heartbeat.log</string>
  <key>StandardErrorPath</key><string>$log_dir/heartbeat.log</string>
</dict></plist>
PLIST
    launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
    launchctl bootstrap "gui/$(id -u)" "$plist"
    echo "LaunchAgent $label loaded; log in $log_dir/heartbeat.log"
}

register() {        # repo label
    local repo=$1 label=$2 dir tarball token
    dir="$HOME/actions-runners/${repo#*/}"
    [ ! -e "$dir/.runner" ] || { echo "mac_runner.sh: $dir is already configured" >&2; return 1; }
    mkdir -p "$dir"
    tarball=$(ls -t "$HOME"/actions-runner*/actions-runner-osx-arm64-*.tar.gz "$HOME"/actions-runners/*/actions-runner-osx-arm64-*.tar.gz 2>/dev/null | head -1 || true)
    if [ -z "$tarball" ]; then
        "$gh" release download --repo actions/runner --pattern 'actions-runner-osx-arm64-*.tar.gz' --dir "$dir"
        tarball=$(ls "$dir"/actions-runner-osx-arm64-*.tar.gz | head -1)
    fi
    tar -xzf "$tarball" -C "$dir"
    token=$("$gh" api -X POST "repos/$repo/actions/runners/registration-token" --jq .token)
    (cd "$dir" && ./config.sh --unattended --url "https://github.com/$repo" --token "$token" \
        --name "$label-$(hostname -s)" --labels "$label" --replace >/dev/null)
    (cd "$dir" && ./svc.sh install >/dev/null && ./svc.sh start >/dev/null)
    mkdir -p "$config_dir"
    grep -qs "^$repo " "$repos_file" || echo "$repo $label" >> "$repos_file"
    echo "Runner for $repo (label $label) installed in $dir and started."
}

case "${1:-}" in
    status) [ $# -eq 3 ] || usage; runner_status "$2" "$3" ;;
    set) [ $# -eq 3 ] || usage; set_value "$2" "$3" ;;
    sync) [ $# -eq 1 ] || usage; each_repo sync_one ;;
    heartbeat) [ $# -eq 1 ] || usage; heartbeat ;;
    install-launchagent) [ $# -eq 1 ] || usage; install_launchagent ;;
    register) [ $# -eq 3 ] || usage; register "$2" "$3" ;;
    *) usage ;;
esac
