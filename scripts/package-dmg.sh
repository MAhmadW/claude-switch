#!/usr/bin/env bash
# Builds the app for release and packs it into a disk image.
#
#   scripts/package-dmg.sh                 build number 1
#   scripts/package-dmg.sh 42              build number 42
#
# Output, in build/:
#   ClaudeSwitch-<version>.dmg             the app and a shortcut to Applications
#   ClaudeSwitch-<version>.dmg.sha256      its checksum
#
# The version comes from the VERSION file. The app is built for both Apple
# silicon and Intel.
#
# Signing and notarization are off unless these are set in the environment:
#   DEVELOPER_ID       a signing identity, for example
#                      "Developer ID Application: Your Name (ABCDE12345)"
#   NOTARY_KEY_PATH    an App Store Connect API key file (.p8); needs the two
#   NOTARY_KEY_ID      below as well, and DEVELOPER_ID
#   NOTARY_ISSUER_ID
# Without them the app keeps the ad hoc signature the build gives it.
set -euo pipefail
cd "$(dirname "$0")/.."

version=$(tr -d '[:space:]' < VERSION)
build_number=${1:-1}
app=build/Release/ClaudeSwitch.app
binary=$app/Contents/MacOS/ClaudeSwitch
dmg=build/ClaudeSwitch-$version.dmg

step() { printf '\n==> %s\n' "$*"; }
fail() { printf 'package-dmg: %s\n' "$*" >&2; exit 1; }

step "Building $version (build $build_number) for arm64 and x86_64"
ARCHS="arm64 x86_64" scripts/build.sh Release ONLY_ACTIVE_ARCH=NO CURRENT_PROJECT_VERSION="$build_number"

step "Checking the app"
architectures=" $(lipo -archs "$binary") "
case $architectures in *" arm64 "*) ;; *) fail "the app has no arm64 half" ;; esac
case $architectures in *" x86_64 "*) ;; *) fail "the app has no x86_64 half" ;; esac
built_version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
[ "$built_version" = "$version" ] || fail "the app says version $built_version, VERSION says $version"
codesign --verify --deep --strict "$app" || fail "the app's signature does not verify"
"$binary" --help >/dev/null || fail "the app does not run"
echo "universal, version $version, signature valid, runs"

if [ -n "${NOTARY_KEY_PATH:-}" ]; then
  [ -n "${DEVELOPER_ID:-}" ] || fail "notarization needs a Developer ID signature: set DEVELOPER_ID as well"
  [ -n "${NOTARY_KEY_ID:-}" ] || fail "NOTARY_KEY_PATH is set but NOTARY_KEY_ID is not"
  [ -n "${NOTARY_ISSUER_ID:-}" ] || fail "NOTARY_KEY_PATH is set but NOTARY_ISSUER_ID is not"
  [ -r "$NOTARY_KEY_PATH" ] || fail "cannot read the key file at $NOTARY_KEY_PATH"
fi

if [ -n "${DEVELOPER_ID:-}" ]; then
  step "Signing the app as: $DEVELOPER_ID"
  # The hardened runtime and a secure timestamp are both required by Apple's
  # notary service.
  codesign --force --options runtime --timestamp \
    --entitlements ClaudeSwitch/App/ClaudeSwitch.entitlements \
    --sign "$DEVELOPER_ID" "$app" || fail "could not sign the app"
  codesign --verify --deep --strict "$app" || fail "the signed app does not verify"
else
  echo "not signing: DEVELOPER_ID is not set, so the app keeps its ad hoc signature"
fi

step "Packing the disk image"
staging=$(mktemp -d "${TMPDIR:-/tmp}/claude-switch-dmg.XXXXXX")
trap 'rm -rf "$staging"' EXIT
# ditto copies the bundle with its signature and attributes intact.
ditto "$app" "$staging/ClaudeSwitch.app"
ln -s /Applications "$staging/Applications"
rm -f "$dmg" "$dmg.sha256"
# hdiutil now and then fails with "Resource busy", mostly on shared build
# machines, so it gets three tries.
attempt=1
until hdiutil create -volname "Claude Switch" -srcfolder "$staging" -fs HFS+ -format UDZO "$dmg" >/dev/null; do
  [ "$attempt" -lt 3 ] || fail "hdiutil could not create the disk image"
  attempt=$((attempt + 1))
  rm -f "$dmg"
  sleep 5
done

if [ -n "${DEVELOPER_ID:-}" ]; then
  step "Signing the disk image"
  codesign --force --timestamp --sign "$DEVELOPER_ID" "$dmg" || fail "could not sign the disk image"
fi

if [ -n "${NOTARY_KEY_PATH:-}" ]; then
  step "Sending the disk image to Apple for notarization"
  result=$(xcrun notarytool submit "$dmg" --key "$NOTARY_KEY_PATH" --key-id "$NOTARY_KEY_ID" \
    --issuer "$NOTARY_ISSUER_ID" --wait 2>&1) || { printf '%s\n' "$result" >&2; fail "notarization did not complete"; }
  printf '%s\n' "$result"
  case $result in
    *"status: Accepted"*) ;;
    *) fail "Apple did not accept the disk image" ;;
  esac
  # Stapling attaches Apple's approval to the file, so it can be checked
  # without a network connection.
  xcrun stapler staple "$dmg" || fail "could not staple the notarization ticket"
fi

# Last, because signing and stapling both change the file.
step "Writing the checksum"
( cd build && shasum -a 256 "ClaudeSwitch-$version.dmg" > "ClaudeSwitch-$version.dmg.sha256" )
cat "$dmg.sha256"

printf '\nBuilt %s (%s)\n' "$dmg" "$(du -h "$dmg" | cut -f1 | tr -d ' ')"
