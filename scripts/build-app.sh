#!/bin/bash
set -eu
cd "$(dirname "$0")/.."

version=$(cat VERSION)
version_pattern='^[0-9]+\.[0-9]+\.[0-9]+$'
if [[ ! $version =~ $version_pattern ]]; then
    echo 'VERSION 必须为主版本号.次版本号.修订号' >&2
    exit 1
fi

architecture=${MT760_ARCH:-universal}
case $architecture in
    universal) set -- --arch arm64 --arch x86_64 ;;
    native) set -- ;;
    *) echo 'MT760_ARCH 必须为 universal 或 native' >&2; exit 1 ;;
esac

swift build -c release "$@"
binary="$(swift build -c release "$@" --show-bin-path)/MT760Control"
lipo -info "$binary"
case "$architecture/$(lipo -archs "$binary")" in
    'universal/arm64 x86_64'|'universal/x86_64 arm64'|"native/$(uname -m)") ;;
    *) echo '构建产物与请求的架构不一致' >&2; exit 1 ;;
esac

app=dist/MT760Control.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 755 "$binary" "$app/Contents/MacOS/MT760Control"
install -m 644 Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key>
    <string>io.github.thirking.MT760Control</string>
    <key>CFBundleName</key>
    <string>MT760Control</string>
    <key>CFBundleExecutable</key>
    <string>MT760Control</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleShortVersionString</key>
    <string>$version</string>
    <key>CFBundleVersion</key>
    <string>$version</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST
codesign --force --deep --sign - "$app"
codesign --verify --deep --strict "$app"
