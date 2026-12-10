#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="CleanDock"
VERSION="1.1"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/${APP_NAME}.app"
STAGING_DIR="$BUILD_DIR/dmg-staging"
DMG_PATH="$BUILD_DIR/${APP_NAME}-${VERSION}.dmg"

# 1. App-Bundle frisch bauen & signieren
"$ROOT_DIR/Scripts/build_app.sh"

# 2. Staging-Verzeichnis mit CleanDock.app + Applications-Symlink vorbereiten
echo "==> Bereite DMG-Inhalt vor..."
rm -rf "$STAGING_DIR" "$DMG_PATH"
mkdir -p "$STAGING_DIR"
cp -R "$APP_BUNDLE" "$STAGING_DIR/${APP_NAME}.app"
ln -s /Applications "$STAGING_DIR/Applications"

# 3. Komprimiertes macOS-DMG (UDZO) erstellen
echo "==> Erstelle ${DMG_PATH}..."
hdiutil create \
    -volname "$APP_NAME" \
    -srcfolder "$STAGING_DIR" \
    -ov \
    -format UDZO \
    "$DMG_PATH"

rm -rf "$STAGING_DIR"

echo "==> DMG erfolgreich erstellt:"
echo "    $DMG_PATH"
