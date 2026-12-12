#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Script de Empaquetado y Distribución: NotchPanel
# Genera NotchPanel.dmg con soporte drag-and-drop y Hardened Runtime
# ==============================================================================

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"

SCHEME="NotchPanel"
PROJECT="Notch.xcodeproj"
CONFIGURATION="Release"
# Usamos /tmp para evitar atributos extendidos de iCloud/Desktop que rompen codesign
BUILD_DIR="$(mktemp -d /tmp/NotchPanelBuild.XXXXXX)"
trap 'rm -rf "$BUILD_DIR"' EXIT

ARCHIVE_PATH="$BUILD_DIR/NotchPanel.xcarchive"
DMG_STAGING="$BUILD_DIR/dmg_staging"
DMG_NAME="NotchPanel.dmg"
TEMP_DMG="$BUILD_DIR/$DMG_NAME"
FINAL_DMG="$PROJECT_DIR/$DMG_NAME"

echo "==> 1. Purgando caché de compilación..."
rm -rf "$PROJECT_DIR/build"
rm -f "$FINAL_DMG"
xcodebuild clean \
    -project "$PROJECT" \
    -scheme "$SCHEME" \
    -configuration "$CONFIGURATION" \
    -quiet

echo "==> 2. Compilando y archivando target '$SCHEME'..."
xcodebuild archive \
    -project "$PROJECT" \
    -scheme "$SCHEME" \
    -configuration "$CONFIGURATION" \
    -archivePath "$ARCHIVE_PATH" \
    -destination 'generic/platform=macOS' \
    -quiet

APP_SOURCE="$ARCHIVE_PATH/Products/Applications/Notch.app"
if [ ! -d "$APP_SOURCE" ]; then
    echo "Error: No se encontró la aplicación en $APP_SOURCE"
    exit 1
fi

echo "==> 3. Preparando aplicación y resolviendo firma de código..."
mkdir -p "$DMG_STAGING"
APP_TARGET="$DMG_STAGING/NotchPanel.app"
# ditto --norsrc copia el bundle sin resource forks ni metadatos de Finder
ditto --norsrc "$APP_SOURCE" "$APP_TARGET"
xattr -cr "$APP_TARGET"
find "$APP_TARGET" -name '.DS_Store' -delete

# Detección automática de identidad de firma (Developer ID > Apple Development > Ad-hoc)
SIGNING_IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null | grep "Developer ID Application" | head -n 1 | awk -F '"' '{print $2}' || true)
if [ -z "$SIGNING_IDENTITY" ]; then
    SIGNING_IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null | grep "Apple Development" | head -n 1 | awk -F '"' '{print $2}' || true)
fi
if [ -z "$SIGNING_IDENTITY" ]; then
    SIGNING_IDENTITY="-"
    echo "    Identidad: Ad-hoc (-)"
else
    echo "    Identidad: $SIGNING_IDENTITY"
fi

codesign --force --deep --options runtime --sign "$SIGNING_IDENTITY" "$APP_TARGET"
codesign --verify --deep --strict "$APP_TARGET"

echo "==> 4. Inyectando enlace simbólico a /Applications..."
ln -s /Applications "$DMG_STAGING/Applications"

echo "==> 5. Generando imagen de disco ($DMG_NAME)..."
hdiutil create \
    -volname "NotchPanel" \
    -srcfolder "$DMG_STAGING" \
    -ov \
    -format UDZO \
    "$TEMP_DMG"

mv "$TEMP_DMG" "$FINAL_DMG"

echo "==> 6. Limpiando archivos temporales..."
echo "==> Proceso completado con éxito:"
echo "    Instalador: $FINAL_DMG"
