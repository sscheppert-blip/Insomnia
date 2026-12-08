#!/bin/bash
# Kopiert Insomnia.app nach /Programme und startet die App.
# Den Hintergrunddienst installierst du danach in der App (Button "Installieren …").
set -euo pipefail
cd "$(dirname "$0")/.."

[[ -d build/Insomnia.app ]] || scripts/build.sh

osascript -e 'quit app id "app.insomnia.Insomnia"' 2>/dev/null || true
sleep 1
rm -rf /Applications/Insomnia.app
ditto build/Insomnia.app /Applications/Insomnia.app
xattr -dr com.apple.quarantine /Applications/Insomnia.app 2>/dev/null || true
open /Applications/Insomnia.app
echo "Insomnia liegt jetzt in /Applications."
