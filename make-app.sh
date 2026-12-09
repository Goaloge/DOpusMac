#!/bin/zsh
# Baut DOpusMac.app (Release) nach build/DOpusMac.app (ad-hoc signiert, nur für den eigenen Mac)
set -e
cd "$(dirname "$0")"
swift build -c release
APP="build/DOpusMac.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/DOpusMac "$APP/Contents/MacOS/DOpusMac"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>DOpusMac</string>
  <key>CFBundleDisplayName</key><string>DOpusMac</string>
  <key>CFBundleIdentifier</key><string>local.dopus.mac</string>
  <key>CFBundleExecutable</key><string>DOpusMac</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true
echo "Fertig: $(pwd)/$APP"
