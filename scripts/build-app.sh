#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

swift build -c release
binary="$(swift build -c release --show-bin-path)/MT760Control"
app=dist/MT760Control.app
mkdir -p "$app/Contents/MacOS"
install -m 755 "$binary" "$app/Contents/MacOS/MT760Control"
cat > "$app/Contents/Info.plist" <<'PLIST'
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
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST
codesign --force --deep --sign - "$app"
codesign --verify --deep --strict "$app"
