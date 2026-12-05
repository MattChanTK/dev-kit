#!/bin/bash
# kit/ios/select_xcode.sh with a fake xcodebuild on PATH. The fake writes its second line late, as the real one can:
# a `| head -1 | grep -q` pipe under pipefail then dies of SIGPIPE and reports the active Xcode as missing.
set -uo pipefail
# 0.0 as the missing version: no Xcode_0.0.app anywhere, so the script never runs sudo xcode-select (GitHub images have Xcode_26.x.app).
here=$(cd "$(dirname "$0")" && pwd)
checks=0 fails=0
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/xcodebuild" <<'X'
#!/bin/bash
echo "Xcode 27.2"; sleep 0.3; echo "Build version 27B52"
X
chmod +x "$tmp/xcodebuild"
is() { checks=$((checks+1)); [ "$2" = "$3" ] || { fails=$((fails+1)); echo "FAIL $1: got '$2' want '$3'"; }; }
PATH="$tmp:$PATH" "$here/select_xcode.sh" 27.2 >/dev/null 2>&1; is "active version passes" $? 0
PATH="$tmp:$PATH" "$here/select_xcode.sh" 27.2 2>&1 | grep -c "not selected" >/dev/null; is "active version no error" "${PIPESTATUS[0]}" 0
PATH="$tmp:$PATH" "$here/select_xcode.sh" 0.0 >/dev/null 2>&1; is "missing version fails" $? 1
[ $fails -eq 0 ] && echo "PASS $checks select_xcode checks" || { echo "FAIL $fails of $checks select_xcode checks"; exit 1; }
