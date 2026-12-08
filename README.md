# Insomnia

Hält den Mac wach, solange eine vorher festgelegte App läuft (z. B. Ableton Live) –
auf Wunsch auch **zugeklappt im Akkubetrieb**. Kein Menüleisten-Zwang.

**[⬇ Download (neuestes Release)](https://github.com/sscheppert-blip/Insomnia/releases/latest)** · Apple Silicon · macOS 13+

<p align="center">
  <img src="docs/screenshots/aktiv.png" width="460" alt="Insomnia aktiv: Ableton Live läuft, Zuklappen möglich">
</p>

## Einstellmöglichkeiten

| Einstellung | Wirkung |
|---|---|
| **Diese Apps halten den Mac wach** | Beliebige Apps per „App auswählen …“ oder aus den gerade laufenden hinzufügen. Sobald eine davon läuft, ist Insomnia aktiv. |
| **Display nicht ausschalten** | Hält zusätzlich den Bildschirm an (sonst schaltet er sich wie gewohnt ab, der Mac läuft weiter). |
| **Zuklappen ohne Ruhezustand** | Mac bleibt auch zugeklappt wach – im Akkubetrieb und ohne externen Monitor. Benötigt den Hintergrunddienst (einmalig installieren, Admin-Passwort). |
| **Akku-Schutz** | Unter der eingestellten Grenze (5–50 %, Standard 10 %) oder bei Überhitzung darf der Mac trotzdem schlafen. |
| **Mitteilung bei Start und Ende** | Meldung, wenn Insomnia aktiv wird oder pausiert – praktisch, wenn die Menüleiste voll ist. |
| **Dock-Symbol, solange aktiv** | Zeigt Insomnia mit „zZ“-Badge im Dock, solange der Schutz greift. |
| **Symbol in der Menüleiste** | Optional, standardmäßig aus. |
| **Bei Anmeldung automatisch starten** | Insomnia läuft unsichtbar mit und wird erst aktiv, wenn eine der Apps startet. |

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/bereit.png" width="380" alt="Insomnia bereit: keine überwachte App geöffnet"></td>
    <td align="center"><img src="docs/screenshots/akkuschutz.png" width="380" alt="Akku-Schutz greift: Zuklappen-Schutz pausiert"></td>
  </tr>
  <tr>
    <td align="center"><b>Bereit</b> – keine überwachte App offen, normaler Ruhezustand</td>
    <td align="center"><b>Akku-Schutz</b> – unter 10 % darf der Mac wieder schlafen</td>
  </tr>
</table>

## Installation

1. [Release](https://github.com/sscheppert-blip/Insomnia/releases/latest) laden, `Insomnia.zip` entpacken, `Insomnia.app` nach **Programme** ziehen.
2. Beim ersten Öffnen blockiert macOS die App (nicht notarisiert):
   **Systemeinstellungen → Datenschutz & Sicherheit → „Trotzdem öffnen“**.
3. Im Fenster unter „Zuklappen ohne Ruhezustand“ auf **Installieren …** klicken (Admin-Passwort, einmalig).

## Bedienung

- Fenster öffnen: Insomnia über Spotlight/Programme starten (auch wenn es schon läuft).
- **Fenster schließen** = Insomnia passt im Hintergrund weiter auf.
- **Insomnia beenden** = Schutz aus, der Mac darf wieder schlafen (fragt nach, solange eine überwachte App läuft).

Prüfen, ob der Mac geschlafen hat bzw. ob Insomnia gerade etwas blockiert:

```bash
pmset -g log | grep -E "Entering Sleep|Wake from" | tail -3
pmset -g | grep SleepDisabled          # 1 = Zuklappen ohne Ruhezustand aktiv
pmset -g assertions | grep -i insomnia
```

## Selbst bauen

Benötigt nur die Xcode Command Line Tools.

```bash
scripts/build.sh      # erzeugt build/Insomnia.app
scripts/install.sh    # kopiert nach /Applications und startet
scripts/dist.sh       # erzeugt dist/Insomnia.zip zum Weitergeben
scripts/uninstall.sh  # entfernt App, Hintergrunddienst und Einstellungen
```

Screenshots neu erzeugen (simulierte Zustände, echte Einstellungen bleiben unberührt):

```bash
.build/release/Insomnia --render-screenshots docs/screenshots
```

## Aufbau

| Teil | Läuft als | Aufgabe |
|---|---|---|
| `Insomnia.app` | Benutzer | erkennt Apps (NSWorkspace, ereignisgesteuert), Power Assertions, UI |
| `insomniad` | root (LaunchDaemon `app.insomnia.helper`) | setzt nur `pmset disablesleep` |

Schutzmechanismen des Helfers: Reset beim Start/Neustart, Hold endet mit der
XPC-Verbindung (App beendet/abgestürzt), Akku-Grenze (Hysterese +5 %),
Überhitzung (thermal serious/critical), Reset bei Deinstallation.

## Lizenz

Public Domain ([Unlicense](LICENSE)).
