#!/bin/bash
# Builds a Developer ID signed, notarized build/Ramble-<version>.zip for a GitHub release.
#
# One-time setup (needs a paid Apple Developer account):
#   1. Xcode > Settings > Accounts > your team > Manage Certificates > + > Developer ID Application
#   2. Create an app-specific password at https://account.apple.com (Sign-In and Security), then run
#        xcrun notarytool store-credentials ramble-notary --apple-id YOU@example.com --team-id YOURTEAMID
#      and paste the password when asked. It is stored in your keychain, not in this repo.
#   3. Sparkle's update key: build once, then run
#        build/DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_keys --account ramble
#      The private key stays in your keychain; the public key goes in project.yml (SUPublicEDKey).
set -euo pipefail
cd "$(dirname "$0")/.."

profile="${RAMBLE_NOTARY_PROFILE:-ramble-notary}"
identity=$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application/ {print $2; exit}')
[ -n "$identity" ] || { echo "No Developer ID Application certificate found. See the setup steps at the top of this script."; exit 1; }
version=$(awk -F'"' '/CFBundleShortVersionString/ {print $2}' project.yml)
build=$(awk -F'"' '/CFBundleVersion:/ {print $2}' project.yml)
min_os=$(awk -F'"' '/macOS:/ {print $2; exit}' project.yml)
sparkle_bin=build/DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin
app=build/Ramble.app
zip=build/Ramble-$version.zip

RAMBLE_SIGN_IDENTITY=- ./scripts/build.sh

# Sign inside out with the hardened runtime and a secure timestamp, as notarization requires.
find "$app/Contents/Frameworks" -name "*.dylib" -print0 2>/dev/null |
  xargs -0 -r codesign --force --options runtime --timestamp --sign "$identity"
sign() { codesign --force --options runtime --timestamp --sign "$identity" "$@"; }
sparkle="$app/Contents/Frameworks/Sparkle.framework/Versions/B"
sign "$sparkle/XPCServices/Installer.xpc"
sign --preserve-metadata=entitlements "$sparkle/XPCServices/Downloader.xpc"
sign "$sparkle/Autoupdate"
sign "$sparkle/Updater.app"
sign "$app/Contents/Frameworks/Sparkle.framework"
codesign --force --options runtime --timestamp --entitlements Ramble/Ramble.entitlements --sign "$identity" "$app"
codesign --verify --strict --deep "$app"
echo "Signed with $identity"

rm -f "$zip"
ditto -c -k --norsrc --keepParent "$app" "$zip"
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
ditto -c -k --norsrc --keepParent "$app" "$zip"
spctl --assess --type execute -vv "$app"
# Unzip the way people do (Finder and unzip, not ditto) and check the signature survived. Stray "._" files
# from extended attributes once broke Sparkle's signature this way, so Gatekeeper refused to open Ramble.
check=$(mktemp -d)
unzip -q "$zip" -d "$check"
zipinfo -1 "$zip" | grep -qE '(^|/)\._|__MACOSX' && { echo "The zip contains ._ files."; exit 1; }
codesign --verify --strict --deep "$check/Ramble.app" || { echo "The unzipped app's signature is broken."; exit 1; }
rm -rf "$check"
echo "SHA-256: $(shasum -a 256 "$zip" | cut -d' ' -f1)"
# A copy with a fixed name, so https://github.com/vishwakt/ramble/releases/latest/download/Ramble.zip always works.
cp "$zip" build/Ramble.zip

# The update feed. Installed copies read releases/latest/download/appcast.xml, so attach it to every
# release. Sparkle installs the zip only if its signature matches the public key inside the app.
signature=$("$sparkle_bin/sign_update" --account ramble "$zip")
cat > build/appcast.xml <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Ramble</title>
    <item>
      <title>Ramble $version</title>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$min_os</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>https://github.com/vishwakt/ramble/releases/tag/v$version</sparkle:fullReleaseNotesLink>
      <enclosure url="https://github.com/vishwakt/ramble/releases/download/v$version/Ramble-$version.zip" $signature type="application/octet-stream"/>
    </item>
  </channel>
</rss>
XML
echo "Release ready: $zip, build/Ramble.zip and build/appcast.xml (upload all three to the GitHub release)"
