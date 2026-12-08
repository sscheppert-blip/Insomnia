#!/bin/bash
# Entfernt den Insomnia-Hintergrunddienst und erlaubt den Ruhezustand wieder.
set -uo pipefail

LABEL="app.insomnia.helper"
if [[ $EUID -ne 0 ]]; then echo "Muss als root laufen." >&2; exit 1; fi

launchctl bootout "system/$LABEL" 2>/dev/null || true
/usr/bin/pmset -a disablesleep 0
rm -f "/Library/LaunchDaemons/$LABEL.plist" "/Library/PrivilegedHelperTools/$LABEL"
echo "Insomnia-Helfer entfernt."
