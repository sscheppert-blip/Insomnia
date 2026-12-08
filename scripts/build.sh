#!/bin/bash
# Baut build/Insomnia.app (ad-hoc signiert, kein Developer-Konto nötig).
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
BIN="$(swift build -c release --show-bin-path)"
APP="build/Insomnia.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Insomnia" "$BIN/insomniad" "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
cp Resources/helper-install.sh Resources/helper-uninstall.sh "$APP/Contents/Resources/"

if [[ ! -f build/AppIcon.icns ]]; then
    rm -rf build/AppIcon.iconset
    swift scripts/make-icon.swift build/AppIcon.iconset
    iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$APP/Contents/Resources/"

codesign --force --sign - --identifier app.insomnia.helper "$APP/Contents/MacOS/insomniad"
codesign --force --sign - "$APP"
echo "Fertig: $APP"
