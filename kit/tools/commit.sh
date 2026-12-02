#!/bin/bash
# Stages the named files, scans them for secrets (tools/scan_secrets.py), and commits.
# No Co-authored-by trailer unless KIT_ATTRIBUTION is set (environment or kit.env), or --co-author is passed.
#   tools/commit.sh "Subject line" file1 file2 …       (a body: put it after a blank line in the subject, e.g. $'Subject\n\nBody')
#   tools/commit.sh --co-author "Name <email>" "Subject line" file…
# --co-author overrides KIT_ATTRIBUTION for that commit. Never stages everything: only the files named.
# Prints the new commit's hash and size, or what the scan found.
set -uo pipefail
source "$(dirname "$0")/lib.sh"
co_author=
while [ $# -gt 0 ]; do
    case "$1" in
        --co-author)
            [ $# -ge 2 ] && [ -n "$2" ] || { echo 'commit.sh: --co-author needs "Name <email>"'; exit 2; }
            co_author=$2
            shift 2
            ;;
        --)
            shift
            break
            ;;
        -*)
            echo "commit.sh: unknown option $1"
            exit 2
            ;;
        *)
            break
            ;;
    esac
done
[ $# -ge 2 ] || { echo 'Usage: tools/commit.sh [--co-author "Name <email>"] "message" file…'; exit 1; }
message=$1; shift
[ -n "$co_author" ] && ATTRIBUTION="Co-authored-by: $co_author"
git add -- "$@" || exit 1
if ! python3 "$KIT_DIR/tools/scan_secrets.py"; then echo "Nothing committed: unstage it (git restore --staged <file>) and fix it"; exit 1; fi
git_commit -- "$message" || exit 1
echo "$(git log --oneline -1)  ($(git diff --shortstat HEAD~1 HEAD | sed 's/^ //'))"
left=$(git status --short | grep -v '^??' | wc -l | tr -d ' ')
[ "$left" != "0" ] && echo "Still changed, not committed: $left file(s)"
exit 0
