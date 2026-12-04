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

step "Writing the checksum"
( cd build && shasum -a 256 "ClaudeSwitch-$version.dmg" > "ClaudeSwitch-$version.dmg.sha256" )
cat "$dmg.sha256"

printf '\nBuilt %s (%s)\n' "$dmg" "$(du -h "$dmg" | cut -f1 | tr -d ' ')"
