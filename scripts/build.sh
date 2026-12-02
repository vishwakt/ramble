#!/bin/bash
# Builds build/Ramble.app (Release, ad-hoc signed) and build/Ramble.zip.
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
ditto -c -k --keepParent build/Ramble.app build/Ramble.zip
echo "Built build/Ramble.app and build/Ramble.zip"
