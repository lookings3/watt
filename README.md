# Watt

English | [한국어](README.ko.md) | [Deutsch](README.de.md) | [日本語](README.ja.md)

| Battery summary | Expanded panel |
| :---: | :---: |
| <img src="docs/screenshot.png" alt="Watt battery summary" width="270"> | <img src="docs/screenshot-expanded.png" alt="Watt power flow and history" width="270"> |

A menu bar battery app for Apple silicon MacBooks. Click the battery icon to see the charge level, time remaining, power use, and temperature, or to toggle Low Power Mode. Expand **Power Flow and History** to see where power is going, check battery health, or view the 24-hour and 7-day charts.

## Requirements

- Apple silicon MacBook
- macOS 14 or later

Developed on an M5 MacBook running macOS 27. Temperature or some power values may not appear on other models.

The panel uses Liquid Glass on macOS 26 and newer and the standard macOS menu material on earlier versions.

## Install

1. Download `Watt.dmg` from Releases.
2. Move `Watt.app` to `Applications` and open it.
3. Watt isn't notarized, so macOS may block the first launch. Go to System Settings > Privacy & Security and choose Open Anyway.

Watt has no Dock icon. It appears in the menu bar.

## Language

Watt is available in English, Korean, German, and Japanese. It follows your Mac's language and falls back to English. To choose a language, expand **Power Flow and History**, open the gear menu, and choose **Watt Settings…**.

## Low Power Mode permission

macOS requires administrator rights to change Low Power Mode. The first time you turn on the switch, a password prompt appears once and this rule is installed at `/etc/sudoers.d/watt-lowpower`:

```
<user> ALL=(root) NOPASSWD: /usr/bin/pmset -a lowpowermode 0, /usr/bin/pmset -a lowpowermode 1
```

Only those two commands run without a password. Watt never receives or stores your password, and nothing is installed unless you use this feature.

## Uninstall

Open **Watt Settings…** from the gear menu in the expanded panel and choose **Completely remove Watt…**. This removes the permission, launch settings, and history, and moves the app to the Trash.

If you dragged the app to the Trash instead, these commands remove what's left:

```bash
sudo rm -f /etc/sudoers.d/watt-lowpower
launchctl bootout gui/$(id -u)/local.watt.menubar 2>/dev/null
rm -f ~/Library/LaunchAgents/local.watt.menubar.plist
rm -rf ~/Library/Application\ Support/Watt
```

## Build

Requires Xcode with the macOS 27 SDK.

```bash
./build.sh --build-system native
./make-dmg.sh --build-system native
./demo.sh
./preview.sh
```

`build.sh` creates `Watt.app`, `make-dmg.sh` creates `dist/Watt.dmg`, and `demo.sh` simulates power states so you can check the screens without a charger. `preview.sh` opens Watt Preview, a separate app with sliders for every state, so you can check the icon and panel with made-up values.

## Notes

- macOS refreshes power values about once a minute.
- The SMC is used only to read temperature. Watt doesn't control charging. Use the built-in macOS charge limit instead.

## License

MIT
