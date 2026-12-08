#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
app="Vic Screenshot App.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/ScreenshotTool" "$app/Contents/MacOS/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key>
	<string>ScreenshotTool</string>
	<key>CFBundleIdentifier</key>
	<string>dev.local.ScreenshotTool</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon.icns</string>
	<key>CFBundleDisplayName</key>
	<string>Vic Screenshot App</string>
	<key>CFBundleName</key>
	<string>Vic Screenshot App</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>1.0</string>
	<key>CFBundleVersion</key>
	<string>1</string>
	<key>LSMinimumSystemVersion</key>
	<string>14.0</string>
	<key>LSUIElement</key>
	<true/>
	<key>NSScreenCaptureUsageDescription</key>
	<string>Screenshot captures the screen region you select.</string>
</dict>
</plist>
PLIST
codesign --force --options runtime --sign - "$app"
echo "Built $app"
