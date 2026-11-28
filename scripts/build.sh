#!/usr/bin/env bash
# Builds ClaudeSwitch.app from the command line.
#
#   scripts/build.sh              Debug build
#   scripts/build.sh Release      Release build
#   VERBOSE=1 scripts/build.sh    show the full xcodebuild output
#
# Anything after the configuration is passed straight to xcodebuild, for
# example: scripts/build.sh Release CURRENT_PROJECT_VERSION=42
#
# Output: build/<configuration>/ClaudeSwitch.app
# The app's version comes from the VERSION file at the repo root.
set -euo pipefail
cd "$(dirname "$0")/.."

config=${1:-Debug}
[ $# -gt 0 ] && shift

# xcodebuild only warns about an unknown configuration and then builds its
# default one, so the name is checked here.
case $config in
  Debug|debug)     config=Debug ;;
  Release|release) config=Release ;;
  *)
    echo "usage: scripts/build.sh [Debug|Release] [xcodebuild settings...]" >&2
    exit 2
    ;;
esac

version=$(tr -d '[:space:]' < VERSION)

quiet=-quiet
[ -n "${VERBOSE:-}" ] && quiet=

# ARCHS defaults to this machine's architecture. Set ARCHS="arm64 x86_64" in
# the environment for a universal build.
xcodebuild \
  -project ClaudeSwitch.xcodeproj \
  -target ClaudeSwitch \
  -configuration "$config" \
  ARCHS="${ARCHS:-$(uname -m)}" \
  MARKETING_VERSION="$version" \
  $quiet \
  build "$@"

echo "Built build/$config/ClaudeSwitch.app (version $version)"
