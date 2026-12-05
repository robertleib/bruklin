#!/bin/bash
# Builds "build/brüklin.app" (universal: Apple Silicon + Intel) and build/bruklin.zip.
# Needs Xcode Command Line Tools:  xcode-select --install
#
# Optional, for sharing without Gatekeeper warnings (needs a paid Apple Developer account):
#   DEVELOPER_ID="Developer ID Application: Your Name (TEAMID)" \
#   NOTARY_PROFILE=bruklin-notary ./scripts/build.sh
# Create the notary profile once with:
#   xcrun notarytool store-credentials bruklin-notary --apple-id you@example.com --team-id TEAMID
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-1.0.0}"
BUNDLE_ID="${BUNDLE_ID:-com.robertleib.bruklin}"
APP="build/brüklin.app"   # folder name is what Finder shows

rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# One release build per architecture (works with just the Command Line Tools), then merge.
for arch in arm64 x86_64; do
  swift build -c release --arch "$arch" --product bruklin
done
lipo -create -output "$APP/Contents/MacOS/bruklin" \
  .build/arm64-apple-macosx/release/bruklin .build/x86_64-apple-macosx/release/bruklin
cp Icon/Bruklin.icns "$APP/Contents/Resources/Bruklin.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>brüklin</string>
  <key>CFBundleDisplayName</key><string>brüklin</string>
  <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
  <key>CFBundleExecutable</key><string>bruklin</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>LSMinimumSystemVersion</key><string>11.0</string>
  <key>LSUIElement</key><true/>
  <key>CFBundleIconFile</key><string>Bruklin</string>
  <key>NSHumanReadableCopyright</key><string>No sleep till brüklin.</string>
</dict></plist>
PLIST

if [[ -n "${DEVELOPER_ID:-}" ]]; then
  codesign --force --options runtime --timestamp --sign "$DEVELOPER_ID" "$APP"
else
  codesign --force --sign - "$APP"   # ad-hoc: fine for you, friends get a Gatekeeper prompt
fi

ditto -c -k --keepParent "$APP" build/bruklin.zip

if [[ -n "${DEVELOPER_ID:-}" && -n "${NOTARY_PROFILE:-}" ]]; then
  xcrun notarytool submit build/bruklin.zip --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP"
  rm build/bruklin.zip && ditto -c -k --keepParent "$APP" build/bruklin.zip
fi

echo "Built $APP and build/bruklin.zip (v$VERSION)"
