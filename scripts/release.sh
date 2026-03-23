#!/usr/bin/env bash
set -euo pipefail

# One-step release builder for BOC-Rate-Monitor.
# - Builds in a local non-FileProvider temp directory.
# - Packages .app bundle.
# - Cleans xattrs / AppleDouble files.
# - Codesigns (ad-hoc by default, or Developer ID if provided).
# - Creates .dmg and copies artifacts back to project dist-release/.

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="${APP_NAME:-BOC-Rate-Monitor}"
BIN_NAME="${BIN_NAME:-BOC_menu_bar_monitor}"
BUNDLE_ID="${BUNDLE_ID:-com.chris.boc-rate-monitor}"
VERSION="${VERSION:-1.0.0}"
BUILD_ROOT="${BUILD_ROOT:-$HOME/DevLocalBuilds/BOC-Rate-Monitor}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}" # "-" = ad-hoc
ICON_SOURCE="${ICON_SOURCE:-$PROJECT_ROOT/assets/app-icon.png}"
ICON_ICNS_SOURCE="${ICON_ICNS_SOURCE:-$PROJECT_ROOT/assets/app-icon.icns}"
ICON_NAME="AppIcon"

echo "==> Project: $PROJECT_ROOT"
echo "==> Build root: $BUILD_ROOT"
echo "==> App: $APP_NAME  Version: $VERSION"
echo "==> Signing identity: $SIGN_IDENTITY"

rm -rf "$BUILD_ROOT"
mkdir -p "$BUILD_ROOT"

echo "==> Sync project to clean local build root"
rsync -a --delete \
  --exclude ".build" \
  --exclude "dist" \
  --exclude "dist-release" \
  --exclude ".git" \
  "$PROJECT_ROOT/" "$BUILD_ROOT/project/"

cd "$BUILD_ROOT/project"

echo "==> Build release"
swift build -c release

DIST_DIR="$BUILD_ROOT/out"
APP_DIR="$DIST_DIR/$APP_NAME.app"
DMG_PATH="$DIST_DIR/$APP_NAME-$VERSION.dmg"
RESOURCES_DIR="$APP_DIR/Contents/Resources"

mkdir -p "$APP_DIR/Contents/MacOS" "$RESOURCES_DIR"
cp ".build/release/$BIN_NAME" "$APP_DIR/Contents/MacOS/$APP_NAME"
chmod +x "$APP_DIR/Contents/MacOS/$APP_NAME"

if [[ -f "$ICON_ICNS_SOURCE" ]]; then
  echo "==> Use provided app icon (.icns)"
  cp "$ICON_ICNS_SOURCE" "$RESOURCES_DIR/$ICON_NAME.icns"
elif [[ -f "$ICON_SOURCE" ]]; then
  echo "==> Build app icon (.icns)"
  ICONSET_DIR="$BUILD_ROOT/$ICON_NAME.iconset"
  rm -rf "$ICONSET_DIR"
  mkdir -p "$ICONSET_DIR"
  sips -z 16 16 "$ICON_SOURCE" --out "$ICONSET_DIR/icon_16x16.png" >/dev/null
  sips -z 32 32 "$ICON_SOURCE" --out "$ICONSET_DIR/icon_16x16@2x.png" >/dev/null
  sips -z 32 32 "$ICON_SOURCE" --out "$ICONSET_DIR/icon_32x32.png" >/dev/null
  sips -z 64 64 "$ICON_SOURCE" --out "$ICONSET_DIR/icon_32x32@2x.png" >/dev/null
  sips -z 128 128 "$ICON_SOURCE" --out "$ICONSET_DIR/icon_128x128.png" >/dev/null
  sips -z 256 256 "$ICON_SOURCE" --out "$ICONSET_DIR/icon_128x128@2x.png" >/dev/null
  sips -z 256 256 "$ICON_SOURCE" --out "$ICONSET_DIR/icon_256x256.png" >/dev/null
  sips -z 512 512 "$ICON_SOURCE" --out "$ICONSET_DIR/icon_256x256@2x.png" >/dev/null
  sips -z 512 512 "$ICON_SOURCE" --out "$ICONSET_DIR/icon_512x512.png" >/dev/null
  sips -z 1024 1024 "$ICON_SOURCE" --out "$ICONSET_DIR/icon_512x512@2x.png" >/dev/null
  iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/$ICON_NAME.icns"
fi

cat > "$APP_DIR/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>
  <string>$APP_NAME</string>
  <key>CFBundleDisplayName</key>
  <string>$APP_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>CFBundleShortVersionString</key>
  <string>$VERSION</string>
  <key>CFBundleExecutable</key>
  <string>$APP_NAME</string>
  <key>CFBundleIconFile</key>
  <string>$ICON_NAME</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>LSUIElement</key>
  <true/>
</dict>
</plist>
EOF

echo "==> Clean metadata then sign"
xattr -cr "$APP_DIR" || true
dot_clean -m "$APP_DIR" || true
find "$APP_DIR" -name "._*" -delete
codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_DIR"

echo "==> Verify signature"
codesign --verify --deep --strict --verbose=2 "$APP_DIR"

if [[ "$SIGN_IDENTITY" == "-" ]]; then
  echo "==> Note: ad-hoc signature used; Gatekeeper check may show rejected (expected for distribution)."
else
  echo "==> Gatekeeper assessment"
  spctl -a -vv --type execute "$APP_DIR"
fi

echo "==> Build DMG"
hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$APP_DIR" \
  -ov -format UDZO \
  "$DMG_PATH" >/dev/null

PROJECT_DIST="$PROJECT_ROOT/dist-release"
mkdir -p "$PROJECT_DIST"
cp -R "$APP_DIR" "$PROJECT_DIST/"
cp "$DMG_PATH" "$PROJECT_DIST/"

echo
echo "Done."
echo "App: $PROJECT_DIST/$APP_NAME.app"
echo "DMG: $PROJECT_DIST/$APP_NAME-$VERSION.dmg"
echo
echo "Run app: open \"$PROJECT_DIST/$APP_NAME.app\""
