#!/bin/bash
# Add dev-kit to a repo: copies kit/ (pinned to this checkout's tag) and, only where missing, the starter docs and settings.
#   ./install.sh <path to target repo>
# Never overwrites a file that is already there. Commits nothing. Later upgrades: kit/tools/kit.sh update.
set -euo pipefail
src=$(cd "$(dirname "$0")" && pwd)
dst=${1:?usage: ./install.sh <target repo>}
[ -d "$dst/.git" ] || [ -f "$dst/.git" ] || { echo "$dst is not a git repo"; exit 1; }
tag=$(git -C "$src" describe --tags --exact-match 2>/dev/null || true)
[ -n "$tag" ] || { echo "Check out a release tag first (git checkout vX.Y.Z)"; exit 1; }
[ ! -e "$dst/kit" ] || { echo "$dst/kit exists; use kit/tools/kit.sh update"; exit 1; }
cp -R "$src/kit" "$dst/kit"; find "$dst/kit" -name __pycache__ -prune -exec rm -rf {} +
echo "$tag" > "$dst/kit/VERSION"
added=()
while IFS= read -r f; do
    rel=${f#"$src/templates/core/"}
    [ -e "$dst/$rel" ] && continue
    mkdir -p "$dst/$(dirname "$rel")"; cp -p "$f" "$dst/$rel"; added+=("$rel")
done < <(find "$src/templates/core" -type f)
if [ ! -e "$dst/kit.env" ]; then
    sed "s/myproject/$(basename "$(cd "$dst" && pwd)")/g" "$dst/kit.env.example" > "$dst/kit.env"; added+=(kit.env)
fi
echo "kit $tag installed in $dst/kit"
printf 'added: %s\n' "${added[@]}"
echo "Next: fill {{...}} in CLAUDE.md and kit.env, run kit/tools/check.sh, commit."
