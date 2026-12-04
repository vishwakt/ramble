#!/bin/bash
# Builds a Developer ID signed, notarized build/Ramble-<version>.zip for a GitHub release.
#
# One-time setup (needs a paid Apple Developer account):
#   1. Xcode > Settings > Accounts > your team > Manage Certificates > + > Developer ID Application
#   2. Create an app-specific password at https://account.apple.com (Sign-In and Security), then run
#        xcrun notarytool store-credentials ramble-notary --apple-id YOU@example.com --team-id YOURTEAMID
#      and paste the password when asked. It is stored in your keychain, not in this repo.
set -euo pipefail
cd "$(dirname "$0")/.."

profile="${RAMBLE_NOTARY_PROFILE:-ramble-notary}"
identity=$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application/ {print $2; exit}')
[ -n "$identity" ] || { echo "No Developer ID Application certificate found. See the setup steps at the top of this script."; exit 1; }
version=$(awk -F'"' '/CFBundleShortVersionString/ {print $2}' project.yml)
app=build/Ramble.app
zip=build/Ramble-$version.zip

RAMBLE_SIGN_IDENTITY=- ./scripts/build.sh

# Sign inside out with the hardened runtime and a secure timestamp, as notarization requires.
find "$app/Contents/Frameworks" -name "*.dylib" -print0 2>/dev/null |
  xargs -0 -r codesign --force --options runtime --timestamp --sign "$identity"
codesign --force --options runtime --timestamp --entitlements Ramble/Ramble.entitlements --sign "$identity" "$app"
codesign --verify --strict --deep "$app"
echo "Signed with $identity"

rm -f "$zip"
ditto -c -k --keepParent "$app" "$zip"
echo "Uploading to Apple for notarization (usually a few minutes)…"
result=$(xcrun notarytool submit "$zip" --keychain-profile "$profile" --wait 2>&1) || true
echo "$result"
if ! grep -q "status: Accepted" <<<"$result"; then
  id=$(awk '/^ *id:/ {print $2; exit}' <<<"$result")
  [ -n "$id" ] && xcrun notarytool log "$id" --keychain-profile "$profile"
  echo "Notarization failed."
  exit 1
fi

# Attach the notarization ticket so the app opens without a network check, then zip the stapled app.
xcrun stapler staple "$app"
rm -f "$zip"
ditto -c -k --keepParent "$app" "$zip"
spctl --assess --type execute -vv "$app"
echo "SHA-256: $(shasum -a 256 "$zip" | cut -d' ' -f1)"
# A copy with a fixed name, so https://github.com/vishwakt/ramble/releases/latest/download/Ramble.zip always works.
cp "$zip" build/Ramble.zip
echo "Release ready: $zip and build/Ramble.zip (upload both to the GitHub release)"
