#!/bin/bash
# Builds build/Brooklyn.app (universal: Apple Silicon + Intel) and build/Brooklyn.zip.
# Needs Xcode Command Line Tools:  xcode-select --install
#
# Optional, for sharing without Gatekeeper warnings (needs a paid Apple Developer account):
#   DEVELOPER_ID="Developer ID Application: Your Name (TEAMID)" \
#   NOTARY_PROFILE=brooklyn-notary ./scripts/build.sh
# Create the notary profile once with:
#   xcrun notarytool store-credentials brooklyn-notary --apple-id you@example.com --team-id TEAMID
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-1.0.0}"
BUNDLE_ID="${BUNDLE_ID:-com.robertleib.brooklyn}"
APP=build/Brooklyn.app

rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

for arch in arm64 x86_64; do
  swiftc -O -target "$arch-apple-macos11.0" -o "build/Brooklyn-$arch" Sources/Brooklyn.swift -framework Cocoa
done
lipo -create -output "$APP/Contents/MacOS/Brooklyn" build/Brooklyn-arm64 build/Brooklyn-x86_64
rm build/Brooklyn-arm64 build/Brooklyn-x86_64
cp Icon/Brooklyn.icns "$APP/Contents/Resources/Brooklyn.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Brooklyn</string>
  <key>CFBundleDisplayName</key><string>Brooklyn</string>
  <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
  <key>CFBundleExecutable</key><string>Brooklyn</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>LSMinimumSystemVersion</key><string>11.0</string>
  <key>LSUIElement</key><true/>
  <key>CFBundleIconFile</key><string>Brooklyn</string>
  <key>NSHumanReadableCopyright</key><string>No sleep till Brooklyn.</string>
</dict></plist>
PLIST

if [[ -n "${DEVELOPER_ID:-}" ]]; then
  codesign --force --options runtime --timestamp --sign "$DEVELOPER_ID" "$APP"
else
  codesign --force --sign - "$APP"   # ad-hoc: fine for you, friends get a Gatekeeper prompt
fi

ditto -c -k --keepParent "$APP" build/Brooklyn.zip

if [[ -n "${DEVELOPER_ID:-}" && -n "${NOTARY_PROFILE:-}" ]]; then
  xcrun notarytool submit build/Brooklyn.zip --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP"
  rm build/Brooklyn.zip && ditto -c -k --keepParent "$APP" build/Brooklyn.zip
fi

echo "Built $APP and build/Brooklyn.zip (v$VERSION)"
