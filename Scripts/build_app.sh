#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="CleanDock"
BUNDLE_ID="com.cleandock.app"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/${APP_NAME}.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"
ICNS_PATH="$BUILD_DIR/AppIcon.icns"

echo "==> Kompiliere ${APP_NAME} (Release) mit Swift Package Manager..."
cd "$ROOT_DIR"
swift build -c release

BIN_DIR="$(swift build -c release --show-bin-path)"
EXECUTABLE="$BIN_DIR/${APP_NAME}"

if [[ ! -f "$EXECUTABLE" ]]; then
    echo "Fehler: Kompilierte Binary nicht gefunden unter $EXECUTABLE" >&2
    exit 1
fi

echo "==> Erstelle App-Bundle unter $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$EXECUTABLE" "$MACOS_DIR/${APP_NAME}"
chmod +x "$MACOS_DIR/${APP_NAME}"

# App-Icon erzeugen (falls noch nicht vorhanden)
if [[ ! -f "$ICNS_PATH" ]]; then
    echo "==> Generiere App-Icon..."
    rm -rf "$ICONSET_DIR"
    swift "$ROOT_DIR/Scripts/generate_icon.swift" "$ICONSET_DIR"
    iconutil -c icns "$ICONSET_DIR" -o "$ICNS_PATH"
    rm -rf "$ICONSET_DIR"
fi
cp "$ICNS_PATH" "$RESOURCES_DIR/AppIcon.icns"

# Info.plist mit aufgelösten Platzhaltern kopieren
sed \
    -e "s/\$(EXECUTABLE_NAME)/${APP_NAME}/g" \
    -e "s/\$(PRODUCT_NAME)/${APP_NAME}/g" \
    -e "s/\$(PRODUCT_BUNDLE_IDENTIFIER)/${BUNDLE_ID}/g" \
    "$ROOT_DIR/CleanDock/Info.plist" > "$CONTENTS_DIR/Info.plist"

echo -n "APPL????" > "$CONTENTS_DIR/PkgInfo"

echo "==> Signiere App-Bundle (Ad-hoc) mit deaktivierter App Sandbox..."
codesign --force --deep --sign - \
    --entitlements "$ROOT_DIR/CleanDock/CleanDock.entitlements" \
    "$APP_BUNDLE"

echo "==> Fertig! Starten mit:"
echo "    open \"$APP_BUNDLE\""
