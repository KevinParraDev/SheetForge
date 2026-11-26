#!/bin/bash
# Compila la app y genera "build/SheetForge.app"
#   ./build.sh            compila
#   ./build.sh --install  además la copia a ~/Applications
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP="build/SheetForge.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Unity"
cp "$(swift build -c release --show-bin-path)/SheetForge" "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Unity/SheetForgeImporter.cs Unity/SheetForge.Editor.asmdef "$APP/Contents/Resources/Unity/"

# Icono (se genera una vez)
if [[ ! -f build/AppIcon.icns ]]; then
    ICONSET="build/AppIcon.iconset"
    rm -rf "$ICONSET" && mkdir -p "$ICONSET"
    swift Scripts/make_icon.swift build/icon_1024.png
    for s in 16 32 128 256 512; do
        sips -z $s $s build/icon_1024.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
        sips -z $((s * 2)) $((s * 2)) build/icon_1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
    done
    iconutil -c icns "$ICONSET" -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "OK: $APP"

if [[ "${1:-}" == "--install" ]]; then
    mkdir -p "$HOME/Applications"
    rm -rf "$HOME/Applications/SheetForge.app"
    cp -R "$APP" "$HOME/Applications/"
    # Avisa a Finder/Dock del icono nuevo
    touch "$HOME/Applications/SheetForge.app"
    echo "Instalada en ~/Applications/SheetForge.app"
fi
