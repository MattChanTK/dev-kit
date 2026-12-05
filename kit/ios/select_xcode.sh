#!/bin/bash
# Make Xcode <version> the active one for this CI job (the Swift workflow's first Mac step).
#   kit/ios/select_xcode.sh 27.2
# Already active: prints it. Else /Applications/Xcode_<version>.app via sudo xcode-select (GitHub's macOS images).
# Else lists what is installed and exits 1.
set -uo pipefail
want=${1:?usage: kit/ios/select_xcode.sh <version>}
# Read the whole output first: `xcodebuild -version | head -1 | grep -q` dies of SIGPIPE under pipefail when
# xcodebuild writes its second line after head exits, and reported an active Xcode as missing.
active=$(xcodebuild -version 2>/dev/null) || active=
if [ "${active%%$'\n'*}" = "Xcode ${want}" ] || [[ "${active%%$'\n'*}" == "Xcode ${want}."* ]]; then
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
