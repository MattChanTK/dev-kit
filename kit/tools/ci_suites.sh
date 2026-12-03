#!/bin/bash
# Which commands check.sh runs, from an optional suites.conf at the repo root (not inside kit/).
#   kit/tools/ci_suites.sh plan          suite names, one per line, or "default" when there is no config
#   kit/tools/ci_suites.sh run           run those commands from the repo root (default: print and exit 0)
#   kit/tools/ci_suites.sh run <suite>   run that one suite's command
# No suites.conf: default. check.sh then runs every KIT_CHECKS line, as before.
# The smoke suite always runs when it is defined. A changed file that matches no glob runs every suite.
# Push to the main branch, a tag (refs/tags/*), or workflow_dispatch runs every suite.
# Diff: CI_SUITES_BASE...CI_SUITES_HEAD (PR base sha, or the previous tip on a push).
# With neither set: merge-base with origin/$KIT_MAIN_BRANCH against the working tree, plus untracked files.
# No origin ref: every suite. Renames count both paths (--no-renames).
# CI_SUITES_FILES (tests): newline-separated paths, skips git. Globs are bash patterns; * matches '/'.
# path <glob> ignore   the file is matched and adds no suite. First matching path line wins.
# Bash 3.2 (macOS) and BSD tools. No jq, no yq.
# v1.4.0 names still work for one release (drop in v1.6.0): lanes.conf when there is no suites.conf,
# "lane" lines, CI_LANES_* and KIT_LANES_FILE when the new name is unset, and the ci_lanes.sh shim.
set -euo pipefail

for _v in EVENT REF BASE HEAD FILES CONFIG ALL; do
    _old=CI_LANES_$_v
    _new=CI_SUITES_$_v
    if [ -z "${!_new+x}" ] && [ -n "${!_old+x}" ]; then export "$_new=${!_old}"; fi
done
unset _v _old _new
if [ -z "${KIT_SUITES_FILE:-}" ] && [ -n "${KIT_LANES_FILE:-}" ]; then KIT_SUITES_FILE=$KIT_LANES_FILE; fi

suite_names=()
suite_cmds=()
path_globs=()
path_suites=()
files=()
selected=""
force_all=0
CFG=""

usage() { echo "usage: ci_suites.sh plan|run" >&2; exit 2; }

event_name() { printf '%s' "${CI_SUITES_EVENT:-${GITHUB_EVENT_NAME:-}}"; }
ref_name() { printf '%s' "${CI_SUITES_REF:-${GITHUB_REF:-}}"; }

is_zero_sha() {
    case "$1" in
        0000000000000000000000000000000000000000) return 0 ;;
        *) return 1 ;;
    esac
}

valid_suite_name() {
    case "$1" in
        ''|ignore|default|all) return 1 ;;
    esac
    case "$1" in
        *[!A-Za-z0-9_-]*) return 1 ;;
    esac
    case "$1" in
        [A-Za-z]*) return 0 ;;
        *) return 1 ;;
    esac
}

valid_glob() {
    [ -n "$1" ] || return 1
    case "$1" in
        *[[:space:]]*|*'$'*|*'`'*) return 1 ;;
        *'"'*|*"'"*|*'|'*|*';'*|*'&'*|*'('*|*')'*|*'\'*|*'<'*|*'>'*|*'#'*) return 1 ;;
    esac
    return 0
}

suite_known() {
    local name
    for name in "${suite_names[@]+"${suite_names[@]}"}"; do
        if [ "$name" = "$1" ]; then return 0; fi
    done
    return 1
}

command_for() {
    local want=$1 i=0 name
    for name in "${suite_names[@]+"${suite_names[@]}"}"; do
        if [ "$name" = "$want" ]; then
            printf '%s\n' "${suite_cmds[$i]}"
            return 0
        fi
        i=$((i + 1))
    done
    return 1
}

config_path() {
    local p root
    if [ -n "${CI_SUITES_CONFIG:-}" ]; then
        p=$CI_SUITES_CONFIG
    elif [ -n "${KIT_SUITES_FILE:-}" ]; then
        p=$KIT_SUITES_FILE
    else
        root=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
        p=$root/suites.conf
        if [ ! -f "$p" ] && [ -f "$root/lanes.conf" ]; then
            echo "ci_suites: reading lanes.conf; rename it to suites.conf (lanes.conf support ends in v1.6.0)" >&2
            p=$root/lanes.conf
        fi
    fi
    case "$p" in
        /*) printf '%s\n' "$p" ;;
        *) printf '%s\n' "$(pwd)/$p" ;;
    esac
}

trim_left() {
    local s=$1
    while [ "${s# }" != "$s" ]; do s=${s# }; done
    while [ "${s#$'\t'}" != "$s" ]; do s=${s#$'\t'}; done
    printf '%s' "$s"
}

load_config() {
    local line key rest name cmd glob suite i n
    suite_names=()
    suite_cmds=()
    path_globs=()
    path_suites=()
    [ -f "$CFG" ] || return 2
    while IFS= read -r line || [ -n "$line" ]; do
        line=${line%$'\r'}
        line=$(trim_left "$line")
        case "$line" in
            ''|'#'*) continue ;;
        esac
        key=${line%% *}
        if [ "$key" = "$line" ]; then rest=""; else rest=${line#* }; fi
        case "$key" in
            suite|lane)   # lane: v1.4.0 keyword
                case "$rest" in
                    *" "*) name=${rest%% *}; cmd=${rest#* } ;;
                    *) echo "ci_suites: suite '$rest' needs a command ($CFG)" >&2; return 1 ;;
                esac
                if ! valid_suite_name "$name"; then
                    echo "ci_suites: bad suite name '$name' ($CFG)" >&2
                    return 1
                fi
                if suite_known "$name"; then
                    echo "ci_suites: duplicate suite '$name' ($CFG)" >&2
                    return 1
                fi
                suite_names+=("$name")
                suite_cmds+=("$cmd")
                ;;
            path)
                case "$rest" in
                    *" "*) glob=${rest%% *}; suite=${rest#* } ;;
                    *) echo "ci_suites: path '$rest' needs a suite ($CFG)" >&2; return 1 ;;
                esac
                case "$suite" in
                    *" "*) echo "ci_suites: path suite '$suite' must be one word ($CFG)" >&2; return 1 ;;
                esac
                if ! valid_glob "$glob"; then
                    echo "ci_suites: bad glob '$glob' ($CFG)" >&2
                    return 1
                fi
                if [ "$suite" != ignore ] && ! valid_suite_name "$suite"; then
                    echo "ci_suites: bad suite name '$suite' ($CFG)" >&2
                    return 1
                fi
                path_globs+=("$glob")
                path_suites+=("$suite")
                ;;
            *)
                echo "ci_suites: bad line in $CFG: $line" >&2
                return 1
                ;;
        esac
    done <"$CFG"
    if [ "${#suite_names[@]}" -eq 0 ]; then
        echo "ci_suites: $CFG defines no suites" >&2
        return 1
    fi
    i=0
    n=${#path_suites[@]}
    while [ "$i" -lt "$n" ]; do
        suite=${path_suites[$i]}
        if [ "$suite" != ignore ] && ! suite_known "$suite"; then
            echo "ci_suites: unknown suite '$suite' for path '${path_globs[$i]}' ($CFG)" >&2
            return 1
        fi
        i=$((i + 1))
    done
    return 0
}

has_selected() {
    case "$selected" in
        *"|$1|"*) return 0 ;;
        *) return 1 ;;
    esac
}

add_selected() {
    if has_selected "$1"; then return 0; fi
    selected="${selected}|$1|"
}

select_all() {
    local name
    selected=""
    for name in "${suite_names[@]+"${suite_names[@]}"}"; do
        add_selected "$name"
    done
}

match_glob() {
    local file=$1 glob=$2 ok=1 ext=0
    if shopt -q extglob; then ext=1; fi
    shopt -u extglob
    set -f
    case "$file" in
        $glob) ok=0 ;;
    esac
    set +f
    if [ "$ext" -eq 1 ]; then shopt -s extglob; fi
    return "$ok"
}

file_suite() {
    local file=$1 i=0 n glob suite
    n=${#path_globs[@]}
    while [ "$i" -lt "$n" ]; do
        glob=${path_globs[$i]}
        suite=${path_suites[$i]}
        if match_glob "$file" "$glob"; then
            printf '%s\n' "$suite"
            return 0
        fi
        i=$((i + 1))
    done
    printf '%s\n' unmatched
}

classify() {
    local f suite
    if [ "$force_all" = 1 ]; then return 0; fi
    if suite_known smoke; then add_selected smoke; fi
    if [ "${#files[@]}" -eq 0 ]; then
        if ! suite_known smoke; then select_all; fi
        return 0
    fi
    for f in "${files[@]+"${files[@]}"}"; do
        suite=$(file_suite "$f")
        if [ "$suite" = unmatched ]; then
            select_all
            return 0
        fi
        if [ "$suite" != ignore ]; then add_selected "$suite"; fi
    done
}

runs_all() {
    local event ref main
    if [ "${CI_SUITES_ALL:-}" = 1 ]; then return 0; fi
    event=$(event_name)
    ref=$(ref_name)
    case "$event" in
        workflow_dispatch) return 0 ;;
    esac
    case "$ref" in
        refs/tags/*) return 0 ;;
    esac
    main=${KIT_MAIN_BRANCH:-main}
    if [ "$event" = push ] && [ "$ref" = "refs/heads/$main" ]; then return 0; fi
    return 1
}

git_names() {
    local base head_rev main ref mb
    base=${CI_SUITES_BASE:-}
    head_rev=${CI_SUITES_HEAD:-HEAD}
    case "$base" in -*) echo "ci_suites: bad base" >&2; return 1 ;; esac
    case "$head_rev" in -*) echo "ci_suites: bad head" >&2; return 1 ;; esac
    if [ -n "$base" ]; then
        git --no-pager diff -z --name-only --no-renames "${base}...${head_rev}"
        return
    fi
    # Same base as kit_selftest.sh. Every commit on the branch counts, not only HEAD~1.
    main=${KIT_MAIN_BRANCH:-main}
    ref="origin/$main"
    if ! git rev-parse --verify -q "$ref" >/dev/null; then
        echo "ci_suites: no $ref; running all suites" >&2
        return 2
    fi
    mb=$(git merge-base HEAD "$ref") || {
        echo "ci_suites: no merge-base with $ref; running all suites" >&2
        return 2
    }
    git --no-pager diff -z --name-only --no-renames "$mb" || return 1
    git ls-files -z --others --exclude-standard
}

load_changed() {
    local line event base tmp st
    files=()
    force_all=0
    if [ -n "${CI_SUITES_FILES+x}" ]; then
        while IFS= read -r line; do
            if [ -n "$line" ]; then files+=("$line"); fi
        done <<< "${CI_SUITES_FILES}"
        return 0
    fi
    event=$(event_name)
    base=${CI_SUITES_BASE:-}
    if [ "$event" = pull_request ] && { [ -z "$base" ] || is_zero_sha "$base"; }; then
        echo "ci_suites: no PR base; running all suites" >&2
        select_all
        force_all=1
        return 0
    fi
    if [ -n "$base" ] && is_zero_sha "$base"; then
        echo "ci_suites: empty base; running all suites" >&2
        select_all
        force_all=1
        return 0
    fi
    tmp=$(mktemp "${TMPDIR:-/tmp}/ci-suites.XXXXXX")
    git_names >"$tmp" && st=0 || st=$?
    if [ "$st" -eq 2 ]; then
        rm -f "$tmp"
        select_all
        force_all=1
        return 0
    fi
    if [ "$st" -ne 0 ]; then
        rm -f "$tmp"
        return 1
    fi
    while IFS= read -r -d '' line; do
        if [ -n "$line" ]; then files+=("$line"); fi
    done <"$tmp"
    rm -f "$tmp"
    return 0
}

decide() {
    selected=""
    force_all=0
    if runs_all; then
        select_all
        return 0
    fi
    load_changed || return 1
    classify
}

print_selected() {
    local name
    for name in "${suite_names[@]+"${suite_names[@]}"}"; do
        if has_selected "$name"; then printf '%s\n' "$name"; fi
    done
}

run_one() {
    local name=$1 cmd
    if ! command_for "$name" >/dev/null; then
        echo "ci_suites: no command for $name" >&2
        return 1
    fi
    cmd=$(command_for "$name") || return 1
    printf 'ci_suites: %s\n' "$name"
    bash -c "$cmd"
}

run_selected() {
    local name cmd st=0
    for name in "${suite_names[@]+"${suite_names[@]}"}"; do
        if ! has_selected "$name"; then continue; fi
        cmd=$(command_for "$name") || { echo "ci_suites: no command for $name" >&2; return 1; }
        printf 'ci_suites: %s\n' "$name"
        bash -c "$cmd" || st=1
    done
    return "$st"
}

main() {
    local cmd loaded root only
    cmd=${1:-run}
    only=${2:-}
    case "$cmd" in
        plan|run) ;;
        -h|--help) usage ;;
        *) usage ;;
    esac
    CFG=$(config_path)
    root=$(git rev-parse --show-toplevel 2>/dev/null || true)
    if [ -n "$root" ]; then cd "$root"; fi
    load_config && loaded=0 || loaded=$?
    if [ "$loaded" -eq 2 ]; then
        if [ "$cmd" = plan ]; then echo default; else echo "ci_suites: default"; fi
        exit 0
    fi
    if [ "$loaded" -ne 0 ]; then exit 1; fi
    if [ "$cmd" = run ] && [ -n "$only" ]; then
        run_one "$only"
        return
    fi
    decide || exit 1
    if [ "$cmd" = plan ]; then
        print_selected
    else
        run_selected
    fi
}

main "$@"
