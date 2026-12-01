#!/bin/bash
# Self-hosted Mac runner for a PRIVATE repo (personal accounts have no shared runners, so one per repo).
#   kit/tools/mac_runner.sh register owner/repo [label]   # install runner (launchd service) + set repo variable KIT_MAC_RUNNER
#   kit/tools/mac_runner.sh enable owner/repo [label]     # repo already has a runner here: only set KIT_MAC_RUNNER
#   kit/tools/mac_runner.sh hooks owner/repo              # existing runner: turn on job hooks (QA dashboard) and restart it
#   kit/tools/mac_runner.sh remove owner/repo             # stop, unregister, clear KIT_MAC_RUNNER (any visibility)
#   kit/tools/mac_runner.sh audit                         # every runner on this machine; exit 1 if any repo is not private
#   kit/tools/mac_runner.sh check-here                    # push.sh guard: exit 1 if this checkout's repo has a runner and is not private
# register and hooks add job hooks: each job writes a record that qa_dashboard.py shows under "Runner jobs".
# Label defaults to mac. Kit workflow templates use the runner only when the repo is private and KIT_MAC_RUNNER is set.
# Never on a public repo: a fork PR can change the workflow and run code on this machine. Before making a repo
# public, run `remove`. Never prints tokens.
set -euo pipefail
gh=${KIT_GH:-gh}
runners_dir=${KIT_RUNNERS_DIR:-$HOME/actions-runners}
here=$(cd "$(dirname "$0")" && pwd)
usage() { sed -n '3,8p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }

visibility() {      # repo -> private | public | internal | unknown
    local v
    v=$("$gh" api "repos/$1" --jq .visibility 2>/dev/null) || v=
    case "$v" in private|public|internal) echo "$v" ;; *) echo unknown ;; esac
}

require_private() { # repo
    local vis
    vis=$(visibility "$1")
    [ "$vis" = private ] && return 0
    echo "mac_runner.sh: $1 is $vis, not private. Refusing: on a public repo any fork PR could run code on this machine." >&2
    return 1
}

repo_of_url() {     # GitHub URL -> owner/repo (last two path parts, no .git)
    local u=${1%/} rest
    u=${u%.git}
    u=${u//://}          # git@github.com:o/r -> git@github.com/o/r
    rest=${u%/*}
    echo "${rest##*/}/${u##*/}"
}

runner_repo() {     # runner dir -> owner/repo from its .runner file (empty if none)
    local url
    [ -f "$1/.runner" ] || return 0
    url=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1], encoding="utf-8-sig")).get("gitHubUrl", ""))' \
        "$1/.runner" 2>/dev/null) || return 0
    [ -n "$url" ] && repo_of_url "$url"
    return 0
}

runner_dir() { echo "$runners_dir/${1#*/}"; }

set_variable() {    # repo label
    "$gh" variable set KIT_MAC_RUNNER --repo "$1" --body "$2" >/dev/null
    echo "Set KIT_MAC_RUNNER=$2 on $1: kit workflows now run on this runner."
}

lane_dir() {        # same place lane.py and qa_dashboard.py use
    local tmp=${TMPDIR:-}
    [ -n "${KIT_LANE_DIR:-}" ] && { echo "$KIT_LANE_DIR"; return; }
    [ -n "$tmp" ] || tmp=$(getconf DARWIN_USER_TEMP_DIR 2>/dev/null) || tmp=
    echo "${tmp:-/tmp}" | sed 's:/*$::;s:$:/kit-lanes:'
}

install_hooks() {   # runner dir: copy runner_hook.py next to the runner, point the runner's .env at it
    local dir=$1 hooks=$1/kit-hooks ldir ev env_file=$1/.env
    ldir=$(lane_dir)
    mkdir -p "$hooks"
    cp "$here/runner_hook.py" "$hooks/runner_hook.py"
    for ev in started completed; do
        { echo '#!/bin/bash'
          echo "# Job $ev hook for the QA dashboard (kit/tools/mac_runner.sh). Never fails the job."
          printf 'KIT_LANE_DIR=%q python3 -I %q %s >/dev/null 2>&1\n' "$ldir" "$hooks/runner_hook.py" "$ev"
          echo 'exit 0'; } > "$hooks/job_$ev.sh"
        chmod +x "$hooks/job_$ev.sh"
    done
    touch "$env_file"
    grep -Ev '^ACTIONS_RUNNER_HOOK_JOB_(STARTED|COMPLETED)=' "$env_file" > "$env_file.kit-tmp" || true
    { echo "ACTIONS_RUNNER_HOOK_JOB_STARTED=$hooks/job_started.sh"
      echo "ACTIONS_RUNNER_HOOK_JOB_COMPLETED=$hooks/job_completed.sh"; } >> "$env_file.kit-tmp"
    mv "$env_file.kit-tmp" "$env_file"
}

kickstart() {       # runner dir: svc.sh start can load the agent without running it; kickstart makes it listen now.
    if [ -f "$1/.service" ] && command -v launchctl >/dev/null; then
        launchctl kickstart "gui/$(id -u)/$(basename "$(cat "$1/.service")" .plist)"
    fi
}

register() {        # repo label
    local repo=$1 label=$2 dir tarball token
    require_private "$repo"
    dir=$(runner_dir "$repo")
    [ ! -e "$dir/.runner" ] || { echo "mac_runner.sh: $dir is already configured; use enable" >&2; return 1; }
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
    install_hooks "$dir"
    (cd "$dir" && ./svc.sh install >/dev/null && ./svc.sh start >/dev/null)
    kickstart "$dir"
    echo "Runner for $repo (label $label) installed in $dir and started."
    set_variable "$repo" "$label"
}

enable() {          # repo label
    local repo=$1 label=$2
    require_private "$repo"
    [ "$(runner_repo "$(runner_dir "$repo")")" = "$repo" ] || {
        echo "mac_runner.sh: no runner for $repo in $(runner_dir "$repo"); use register" >&2; return 1; }
    set_variable "$repo" "$label"
}

hooks() {           # repo
    local repo=$1 dir
    dir=$(runner_dir "$repo")
    [ "$(runner_repo "$dir")" = "$repo" ] || { echo "mac_runner.sh: no runner for $repo in $dir" >&2; return 1; }
    if pgrep -f "$dir/bin/Runner.Worker" >/dev/null 2>&1; then
        echo "mac_runner.sh: a job is running on $repo's runner; try again when it is done (restart would kill it)" >&2
        return 1
    fi
    install_hooks "$dir"
    (cd "$dir" && { ./svc.sh stop >/dev/null 2>&1 || true; ./svc.sh start >/dev/null; })
    kickstart "$dir"
    echo "Job hooks on for $repo's runner ($dir/kit-hooks); runner restarted. Jobs now show on the QA dashboard."
}

remove() {          # repo
    local repo=$1 dir token
    dir=$(runner_dir "$repo")
    [ "$(runner_repo "$dir")" = "$repo" ] || { echo "mac_runner.sh: no runner for $repo in $dir" >&2; return 1; }
    (cd "$dir" && { ./svc.sh stop >/dev/null 2>&1 || true; ./svc.sh uninstall >/dev/null 2>&1 || true; })
    token=$("$gh" api -X POST "repos/$repo/actions/runners/remove-token" --jq .token)
    (cd "$dir" && ./config.sh remove --token "$token" >/dev/null)
    "$gh" variable delete KIT_MAC_RUNNER --repo "$repo" >/dev/null 2>&1 || true
    echo "Runner for $repo stopped and unregistered; KIT_MAC_RUNNER cleared. Delete $dir when done."
}

unsafe_line() { echo "UNSAFE  $1 is $2 but has a runner in $3: kit/tools/mac_runner.sh remove $1"; }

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
    [ "$found" = 1 ] || echo "No runners in $runners_dir."
    return "$bad"
}

check_here() {
    local url repo dir vis
    url=$(git remote get-url origin 2>/dev/null) || return 0
    repo=$(repo_of_url "$url")
    dir=$(runner_dir "$repo")
    [ "$(runner_repo "$dir")" = "$repo" ] || return 0
    vis=$(visibility "$repo")
    case "$vis" in
        private) return 0 ;;
        unknown) echo "mac_runner.sh: warning: could not check whether $repo is private (it has a runner in $dir)." >&2; return 0 ;;
        *) unsafe_line "$repo" "$vis" "$dir" >&2; return 1 ;;
    esac
}

case "${1:-}" in
    register) [ $# -ge 2 ] && [ $# -le 3 ] || usage; register "$2" "${3:-mac}" ;;
    enable) [ $# -ge 2 ] && [ $# -le 3 ] || usage; enable "$2" "${3:-mac}" ;;
    hooks) [ $# -eq 2 ] || usage; hooks "$2" ;;
    remove) [ $# -eq 2 ] || usage; remove "$2" ;;
    audit) [ $# -eq 1 ] || usage; audit ;;
    check-here) [ $# -eq 1 ] || usage; check_here ;;
    *) usage ;;
esac
