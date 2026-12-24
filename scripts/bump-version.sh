#!/usr/bin/env bash
# Raises the version and the build number in Info.plist, and prints the new version.
# Usage: scripts/bump-version.sh major|minor|patch
set -euo pipefail

type=${1:-}
plist=Resources/Info.plist
number='(0|[1-9][0-9]*)'

version=$(plutil -extract CFBundleShortVersionString raw -o - "$plist")
build=$(plutil -extract CFBundleVersion raw -o - "$plist")
if ! [[ $build =~ ^$number$ ]]; then
  echo "${0##*/}: the build number '$build' in $plist is not a whole number" >&2
  exit 1
fi
if ! [[ $version =~ ^$number\.$number\.$number$ ]]; then
  echo "${0##*/}: the version '$version' in $plist is not MAJOR.MINOR.PATCH" >&2
  exit 1
fi
major=${BASH_REMATCH[1]} minor=${BASH_REMATCH[2]} patch=${BASH_REMATCH[3]}

case $type in
  major) new=$((major + 1)).0.0 ;;
  minor) new=$major.$((minor + 1)).0 ;;
  patch) new=$major.$minor.$((patch + 1)) ;;
  *)
    echo "usage: ${0##*/} major|minor|patch" >&2
    exit 2
    ;;
esac

plutil -replace CFBundleShortVersionString -string "$new" "$plist"
plutil -replace CFBundleVersion -string "$((build + 1))" "$plist"
echo "$new"
