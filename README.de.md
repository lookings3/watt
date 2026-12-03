# Watt

[English](README.md) | [한국어](README.ko.md) | Deutsch | [日本語](README.ja.md)

| Batterieübersicht | Aufgeklapptes Panel |
| :---: | :---: |
| <img src="docs/screenshot.png" alt="Watt-Batterieübersicht" width="270"> | <img src="docs/screenshot-expanded.png" alt="Watt-Energiefluss und Verlauf" width="270"> |

Eine Menüleisten-App für die Batterie von MacBooks mit Apple Silicon. Klicke auf das Batteriesymbol, um Ladestand, Restzeit, Stromverbrauch und Temperatur zu sehen oder den Stromsparmodus umzuschalten. Klappe **Energiefluss und Verlauf** auf, um den Energiefluss, den Batteriezustand und die Diagramme für 24 Stunden oder 7 Tage zu sehen.

## Voraussetzungen

- MacBook mit Apple Silicon
- macOS 14 oder neuer

Entwickelt auf einem M5 MacBook mit macOS 27. Auf anderen Modellen werden die Temperatur oder einzelne Leistungswerte eventuell nicht angezeigt.

Ab macOS 26 verwendet das Panel Liquid Glass. Ältere Versionen verwenden das Standardmaterial des macOS-Menüs.

## Installation

1. Lade `Watt.dmg` unter Releases herunter.
2. Bewege `Watt.app` in den Ordner `Programme` und öffne die App.
3. Watt ist nicht notarisiert, deshalb kann macOS den ersten Start blockieren. Öffne Systemeinstellungen > Datenschutz & Sicherheit und wähle Dennoch öffnen.

Watt hat kein Dock-Symbol. Die App erscheint in der Menüleiste.

## Sprache

Watt ist auf Englisch, Koreanisch, Deutsch und Japanisch verfügbar. Die App folgt der Sprache deines Macs und verwendet sonst Englisch. Klappe **Energiefluss und Verlauf** auf und wähle **Watt-Einstellungen …** im Zahnradmenü, um die Sprache zu ändern.

## Berechtigung für den Stromsparmodus

macOS verlangt Administratorrechte, um den Stromsparmodus zu ändern. Beim ersten Einschalten erscheint einmalig eine Passwortabfrage, und diese Regel wird unter `/etc/sudoers.d/watt-lowpower` installiert:

```
<user> ALL=(root) NOPASSWD: /usr/bin/pmset -a lowpowermode 0, /usr/bin/pmset -a lowpowermode 1
```

Nur diese beiden Befehle laufen ohne Passwort. Watt erhält oder speichert dein Passwort nie, und ohne diese Funktion wird nichts installiert.

## Deinstallation

Öffne **Watt-Einstellungen …** über das Zahnradmenü im aufgeklappten Panel und wähle **Watt vollständig entfernen …**. Dadurch werden Berechtigung, Starteinstellungen und Verlauf gelöscht, und die App wandert in den Papierkorb.

Wenn du die App stattdessen in den Papierkorb gezogen hast, entfernen diese Befehle die Reste:

```bash
sudo rm -f /etc/sudoers.d/watt-lowpower
launchctl bootout gui/$(id -u)/local.watt.menubar 2>/dev/null
rm -f ~/Library/LaunchAgents/local.watt.menubar.plist
rm -rf ~/Library/Application\ Support/Watt
```

## Erstellen

Erfordert Xcode mit dem macOS-27-SDK.

```bash
./build.sh --build-system native
./make-dmg.sh --build-system native
./demo.sh
./preview.sh
```

`build.sh` erstellt `Watt.app`, `make-dmg.sh` erstellt `dist/Watt.dmg`, und `demo.sh` simuliert Stromzustände, damit du die Ansichten ohne Netzteil prüfen kannst. `preview.sh` öffnet Watt Preview, eine separate App mit Schiebereglern für jeden Zustand, damit du Symbol und Panel mit Beispielwerten prüfen kannst.

## Hinweise

- macOS aktualisiert die Leistungswerte etwa einmal pro Minute.
- Der SMC wird nur zum Lesen der Temperatur verwendet. Watt steuert das Laden nicht. Nutze stattdessen das in macOS integrierte Ladelimit.

## Lizenz

MIT
