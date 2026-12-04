#!/bin/zsh
# Build Djie Clean.app into ./dist
#
# The app is re-signed with a real certificate (first "Apple Development" identity, or
# $SIGN_ID) so macOS privacy grants such as Full Disk Access survive rebuilds.
# An ad-hoc signature changes every build and macOS would forget the permission.
set -euo pipefail
cd "$(dirname "$0")"
xcodegen generate --quiet
xcodebuild -project DjieClean.xcodeproj -scheme DjieClean -configuration Release \
  -derivedDataPath build CODE_SIGN_IDENTITY=- -quiet build
rm -rf dist && mkdir -p dist
cp -R "build/Build/Products/Release/Djie Clean.app" dist/

SIGN_ID="${SIGN_ID:-$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development|Developer ID Application/ {print $2; exit}')}"
if [[ -n "$SIGN_ID" ]]; then
  codesign --force --deep --options runtime --entitlements DjieClean.entitlements --sign "$SIGN_ID" "dist/Djie Clean.app"
  echo "Signed with: $SIGN_ID"
else
  echo "No signing identity found; app stays ad-hoc signed (Full Disk Access resets each build)."
fi
echo "OK: dist/Djie Clean.app"

# ./build.sh --install  → also copy to /Applications (where System Settings' "+" picker looks)
if [[ "${1:-}" == "--install" ]]; then
  pkill -x "Djie Clean" 2>/dev/null || true
  rm -rf "/Applications/Djie Clean.app"
  cp -R "dist/Djie Clean.app" /Applications/
  echo "Installed: /Applications/Djie Clean.app"
fi
