#!/bin/bash
# Installiert den Insomnia-Hintergrunddienst (läuft als root).
# Aufruf (als root): helper-install.sh /Pfad/zu/Insomnia.app
set -euo pipefail

BUNDLE="${1:?Pfad zu Insomnia.app fehlt}"
LABEL="app.insomnia.helper"
SRC="$BUNDLE/Contents/MacOS/insomniad"
DST="/Library/PrivilegedHelperTools/$LABEL"
PLIST="/Library/LaunchDaemons/$LABEL.plist"

if [[ $EUID -ne 0 ]]; then echo "Muss als root laufen." >&2; exit 1; fi
if [[ ! -x "$SRC" ]]; then echo "Helfer nicht gefunden: $SRC" >&2; exit 1; fi

# Alten Dienst stoppen (setzt disablesleep dabei selbst zurück).
launchctl bootout "system/$LABEL" 2>/dev/null || true

mkdir -p /Library/PrivilegedHelperTools
install -o root -g wheel -m 755 "$SRC" "$DST"
xattr -c "$DST" 2>/dev/null || true

cat > "$PLIST" <<PLISTEOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>$LABEL</string>
	<key>ProgramArguments</key>
	<array>
		<string>$DST</string>
	</array>
	<key>MachServices</key>
	<dict>
		<key>$LABEL</key>
		<true/>
	</dict>
	<key>RunAtLoad</key>
	<true/>
	<key>KeepAlive</key>
	<true/>
</dict>
</plist>
PLISTEOF
chown root:wheel "$PLIST"
chmod 644 "$PLIST"

# bootstrap kann direkt nach bootout kurz fehlschlagen -> ein paar Versuche.
for i in 1 2 3 4 5; do
    if launchctl bootstrap system "$PLIST" 2>/dev/null; then
        echo "Insomnia-Helfer installiert."
        exit 0
    fi
    sleep 1
done
launchctl bootstrap system "$PLIST"
