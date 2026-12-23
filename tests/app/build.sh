#!/bin/bash
# build.sh <SideStore>: builds the app for a simulator, with the real network code (see prepare.py)
set -euo pipefail
python3 "$(dirname "$0")/prepare.py" "$1"
cd "$1"
sudo xcode-select -s /Applications/Xcode_26.2.app
xcodebuild build -project AltStore.xcodeproj -scheme SideStore -configuration Release \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build/simulator \
  ARCHS=arm64 CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=XYZ0123456 ORG_IDENTIFIER=com.SideStore \
  SWIFT_OPTIMIZATION_LEVEL=-Onone GCC_OPTIMIZATION_LEVEL=0 > build.log 2>&1 ||
  { grep -E -A3 'error:|duplicate symbol|Undefined symbols' build.log | head -100; tail -30 build.log; exit 1; }
