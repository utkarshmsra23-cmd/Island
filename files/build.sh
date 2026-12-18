#!/bin/bash
# Run: bash build.sh   (first time: xcode-select --install)
set -e
cd "$(dirname "$0")"
pkill -x Island || true
OUT="$HOME/Applications/Island.app"
rm -rf "$OUT"
APP="$OUT/Contents"
mkdir -p "$APP/MacOS"
swiftc -parse-as-library -swift-version 5 -O Island.swift -o "$APP/MacOS/Island"
cat > "$APP/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>Island</string>
  <key>CFBundleName</key><string>Island</string>
  <key>CFBundleIdentifier</key><string>local.island</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSCameraUsageDescription</key><string>Show the camera preview in the island.</string>
  <key>NSAppleEventsUsageDescription</key><string>Control Music and Spotify.</string>
  <key>NSCalendarsUsageDescription</key><string>Show your next meeting in the island.</string>
  <key>NSRemindersUsageDescription</key><string>Add reminders from the island.</string>
  <key>NSRemindersFullAccessUsageDescription</key><string>Add reminders from the island.</string>
  <key>NSCalendarsFullAccessUsageDescription</key><string>Show your next meeting in the island.</string>
</dict></plist>
EOF
codesign --force --sign - "$OUT"
mkdir -p "$HOME/Music/Lyrics" "$HOME/Pictures/IslandPets"
open "$OUT"