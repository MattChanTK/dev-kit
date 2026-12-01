#!/bin/bash
# Add dev-kit to a repo: copies kit/ (pinned to this checkout's tag) and, only where missing, the starter docs and settings.
# Agent rules go in AGENTS.md (an existing CLAUDE.md is moved there); CLAUDE.md becomes a symlink to it.
#   ./install.sh <path to target repo> [--ios] [--ops]
# --ops: kit/ops/ (QA dashboard). --ios implies it.
# Never overwrites a file that is already there. Commits nothing. Later upgrades: kit/tools/kit.sh update.
set -euo pipefail
src=$(cd "$(dirname "$0")" && pwd)
dst=${1:?usage: ./install.sh <target repo> [--ios] [--ops]}
ios=0; ops=0
for a in "${@:2}"; do case "$a" in --ios) ios=1; ops=1 ;; --ops) ops=1 ;; *) echo "unknown option $a"; exit 2 ;; esac; done
[ -d "$dst/.git" ] || [ -f "$dst/.git" ] || { echo "$dst is not a git repo"; exit 1; }
tag=$(git -C "$src" describe --tags --exact-match 2>/dev/null || true)
[ -n "$tag" ] || { echo "Check out a release tag first (git checkout vX.Y.Z)"; exit 1; }
[ ! -e "$dst/kit" ] || { echo "$dst/kit exists; use kit/tools/kit.sh update"; exit 1; }
cp -R "$src/kit" "$dst/kit"; find "$dst/kit" -name __pycache__ -prune -exec rm -rf {} +
[ $ios -eq 1 ] || rm -rf "$dst/kit/ios"
[ $ops -eq 1 ] || rm -rf "$dst/kit/ops"
echo "$tag" > "$dst/kit/VERSION"
added=()
"$dst/kit/tools/agent_rules.sh" "$dst" >/dev/null || true   # existing CLAUDE.md -> AGENTS.md before templates
while IFS= read -r f; do
    rel=${f#"$src/templates/core/"}
    [ -e "$dst/$rel" ] && continue
    mkdir -p "$dst/$(dirname "$rel")"; cp -p "$f" "$dst/$rel"; added+=("$rel")
done < <(find "$src/templates/core" -type f)
if [ $ios -eq 1 ]; then
    while IFS= read -r f; do
        rel=${f#"$src/templates/ios/"}
        [ "$rel" = AGENTS.ios.md ] && continue
        [ -e "$dst/$rel" ] && continue
        mkdir -p "$dst/$(dirname "$rel")"; cp -p "$f" "$dst/$rel"; added+=("$rel")
    done < <(find "$src/templates/ios" -type f)
    grep -q '^## iOS (kit/ios/)' "$dst/AGENTS.md" || { cat "$src/templates/ios/AGENTS.ios.md" >> "$dst/AGENTS.md"; added+=("AGENTS.md iOS section"); }
fi
if [ ! -e "$dst/kit.env" ]; then
    sed "s/myproject/$(basename "$(cd "$dst" && pwd)")/g" "$dst/kit.env.example" > "$dst/kit.env"; added+=(kit.env)
fi
"$dst/kit/tools/agent_rules.sh" "$dst" || echo "fix the agent rules files above (one copy in AGENTS.md)"
echo "kit $tag installed in $dst/kit"
printf 'added: %s\n' "${added[@]}"
echo "Next: fill {{...}} in AGENTS.md and kit.env, run kit/tools/check.sh, commit."
