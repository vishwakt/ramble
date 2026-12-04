#!/bin/bash
# Builds build/Ramble.app (Release) and build/Ramble.zip.
# Signs with your Apple Development certificate if you have one, so macOS keeps
# Accessibility permission across rebuilds. Otherwise signs ad-hoc.
# Override with: RAMBLE_SIGN_IDENTITY="<name or SHA-1>" ./scripts/build.sh
# Needs Xcode 16+ and XcodeGen (brew install xcodegen).
set -euo pipefail
cd "$(dirname "$0")/.."

xcodegen generate --quiet
xcodebuild -project Ramble.xcodeproj -scheme Ramble -configuration Release -destination "generic/platform=macOS" ARCHS=arm64 \
  -derivedDataPath build/DerivedData -skipMacroValidation -skipPackagePluginValidation \
  build | grep -E "error:|warning: .*Ramble/|BUILD (SUCCEEDED|FAILED)" || true

app=build/DerivedData/Build/Products/Release/Ramble.app
[ -d "$app" ] || { echo "Build failed"; exit 1; }
rm -rf build/Ramble.app build/Ramble.zip
cp -R "$app" build/Ramble.app

identity="${RAMBLE_SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null \
  | awk '/"Apple Development/ {print $2; exit}')}"
if [ -n "$identity" ]; then
  codesign --force --deep --sign "$identity" build/Ramble.app
  echo "Signed with $(codesign -dvv build/Ramble.app 2>&1 | awk -F= '/^Authority/ {print $2; exit}')"
else
  echo "No Apple Development certificate found; signed ad-hoc (re-grant Accessibility after each install)"
fi
ditto -c -k --norsrc --keepParent build/Ramble.app build/Ramble.zip
echo "Built build/Ramble.app and build/Ramble.zip"
