# Insomnia

Hält den Mac wach, solange eine vorher festgelegte App läuft (z. B. Ableton Live) –
auf Wunsch auch **zugeklappt im Akkubetrieb**. Kein Menüleisten-Zwang.

## Bauen & installieren

```bash
scripts/build.sh      # erzeugt build/Insomnia.app
scripts/install.sh    # kopiert nach /Applications und startet
```

Danach im Fenster unter „Zuklappen ohne Ruhezustand“ auf **Installieren …** klicken
(Admin-Passwort, einmalig). Weitergeben: `scripts/dist.sh` → `dist/Insomnia.zip`.
Entfernen: `scripts/uninstall.sh`.

## Bedienung

- Fenster öffnen: Insomnia über Spotlight/Programme starten (auch wenn es schon läuft).
- **Fenster schließen** = Insomnia passt im Hintergrund weiter auf.
- **Insomnia beenden** = Schutz aus, der Mac darf wieder schlafen.
- Rückmeldung per Mitteilung und (optional) Dock-Symbol mit „zZ“-Badge, Menüleisten-Symbol optional.

## Aufbau

| Teil | Läuft als | Aufgabe |
|---|---|---|
| `Insomnia.app` | Benutzer | erkennt Apps (NSWorkspace, ereignisgesteuert), Power Assertions, UI |
| `insomniad` | root (LaunchDaemon `app.insomnia.helper`) | setzt nur `pmset disablesleep` |

Schutzmechanismen des Helfers: Reset beim Start/Neustart, Hold endet mit der
XPC-Verbindung (App beendet/abgestürzt), Akku-Grenze (Standard 10 %, Hysterese +5 %),
Überhitzung (thermal serious/critical), Reset bei Deinstallation.

## Weitergabe ohne Developer-Konto

Das Release ist für **Apple Silicon** (arm64) gebaut, ab macOS 13.

Die App ist nur ad-hoc signiert. Andere Nutzer müssen sie beim ersten Start unter
**Systemeinstellungen → Datenschutz & Sicherheit → „Trotzdem öffnen“** freigeben.
