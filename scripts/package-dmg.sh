#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

./scripts/build-app.sh
version=$(cat VERSION)
filename="MT760Control-$version-macos.dmg"

staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
ditto dist/MT760Control.app "$staging/MT760Control.app"
ln -s /Applications "$staging/Applications"

hdiutil create -volname MT760Control -srcfolder "$staging" -ov -format UDZO "dist/$filename"
cd dist
shasum -a 256 "$filename" > "$filename.sha256"
