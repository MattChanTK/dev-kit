#!/bin/bash
# Make Xcode <version> the active one for this CI job (the Swift workflow's first Mac step).
#   kit/ios/select_xcode.sh 27.2
# Already active: prints it. Else /Applications/Xcode_<version>.app via sudo xcode-select (GitHub's macOS images).
# Else lists what is installed and exits 1.
set -uo pipefail
want=${1:?usage: kit/ios/select_xcode.sh <version>}
if xcodebuild -version 2>/dev/null | head -1 | grep -q "Xcode ${want}"; then
    xcodebuild -version
    exit 0
fi
if [ -d "/Applications/Xcode_${want}.app" ]; then
    sudo xcode-select -s "/Applications/Xcode_${want}.app" && xcodebuild -version && exit 0
fi
echo "Xcode ${want} is not selected on this runner."
xcodebuild -version || true
ls -d /Applications/Xcode*.app 2>/dev/null || true
exit 1
