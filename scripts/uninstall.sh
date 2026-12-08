#!/bin/bash
# Entfernt Insomnia komplett (App, Hintergrunddienst, Einstellungen).
set -uo pipefail

osascript -e 'quit app id "app.insomnia.Insomnia"' 2>/dev/null || true
sudo /bin/bash -c '
  launchctl bootout system/app.insomnia.helper 2>/dev/null || true
  /usr/bin/pmset -a disablesleep 0
  rm -f /Library/LaunchDaemons/app.insomnia.helper.plist /Library/PrivilegedHelperTools/app.insomnia.helper
'
rm -rf /Applications/Insomnia.app
defaults delete app.insomnia.Insomnia 2>/dev/null || true
echo "Insomnia entfernt."
