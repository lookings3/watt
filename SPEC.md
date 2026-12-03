# Watt specification

A menu bar battery app for Apple silicon MacBooks.

- Target: Apple silicon MacBooks, macOS 14 or later. Developed on an M5 MacBook with macOS 27.
- Distribution: DMG on GitHub Releases, free and not notarized.
- Built with Swift, SwiftUI, and Swift Charts.

## 1. Goal

Work like the macOS battery menu, and add power flow, temperature, and history.

## 2. Features

### 2.1 Menu bar icon

- Shows a battery icon with the level inside it. Its size and digit weight match the macOS battery icon.
- Shows a bolt while charging, and a plug when plugged in but not charging. The body, tip and 9.75pt medium digits are measured to match the macOS icon, and only a three-digit number with a symbol uses smaller 8.25pt digits. Layout uses the visible shape of the digits and symbol so they stay centered.
- Turns yellow in Low Power Mode, with the level drawn in black so it stays readable on a light menu bar.
- Reads Low Power Mode from the system, so changes made outside the app appear immediately.

### 2.2 Low Power Mode switch

- A switch at the top of the summary, below the Battery title. The switch follows the Mac's accent color. Low Power Mode makes the level bar yellow.
- Manual only. There's no automatic switching by level or power source.
- Runs `sudo -n /usr/bin/pmset -a lowpowermode 0|1`.
- Uses a sudo rule that allows only those two commands without a password.
- If the rule is missing, the first use explains why and installs it through the macOS administrator prompt. The app never receives or stores the password.
- Cancelling leaves every other feature working.
- On failure, the switch returns to its real state and the panel shows the reason.

### 2.3 Panel information

- Opens without an arrow, 1pt below the menu bar, aligned to the icon's left edge where space permits.
- On macOS 27 and later, the system tracks the open panel and draws the pressed background behind the icon. The app draws no highlight of its own there. The system doesn't end the session on a second click, so a click on the icon closes the panel.
- Uses regular Liquid Glass on macOS 26 and later and the standard menu material on earlier versions. Both use 16pt corners. The panel closes on an outside click, Escape, or a Space change.
- The summary shows the Low Power Mode switch, status, remaining time, a thin level bar, power use, and temperature. The level bar uses the system accent by default and status colors for Low Power Mode and low battery.
- Power Flow and History expands the same panel. Watt measures the destination before attaching it, then changes the window and content together without an animation. On a small screen, the panel scrolls. The chart selection is preserved until the panel closes.
- On first use, the panel opens to the summary. Watt remembers whether it was last expanded or collapsed, including after a restart.

| Item | Content |
|---|---|
| Status | Charging, on the adapter, assisted by the battery while plugged in, or on battery |
| Time | Time until full or empty, when available |
| Temperature | Battery temperature in °C in the summary, when available |
| Electrical readings | Battery voltage and current in the expanded panel |
| Health | Maximum capacity and cycle count in the expanded panel |

### 2.4 History and charts

- Saves level, power, temperature, charging state, and Low Power Mode state every minute.
- Charts level, power, or temperature over 24 hours or 7 days.
- The time axis always covers the selected period, even with fewer records.
- The plot uses six-hour grid lines for 24 hours and daily grid lines for 7 days. The endpoints are labeled Yesterday or 7 days ago, and Now.
- Points cover 15 minutes in the 24-hour chart and 2 hours in the 7-day chart. Level uses the last value, while power and temperature use the average.
- Level stays one smooth line across periods without records, since it keeps existing while the Mac is idle. Only the time before the first record is shaded as No records.
- The level chart uses stronger shading during charging and shows a charging legend below the plot.
- Power and temperature break the line and shade those periods. Stretches of 4 hours or more in the 24-hour chart are labeled Not in use.
- Power has a 0 W baseline. Temperature always spans at least 10 °C.
- Deletes records after 30 days.

### 2.5 Charge limit

- The app doesn't control charging. It relies on the built-in macOS charge limit.
- The panel has a button that opens the macOS Battery settings.

### 2.6 Power flow

- Appears first in Power Flow and History.
- Shows the flow diagram and a status sentence, followed by adapter input and rated power if available, voltage and current, and battery health.
- Connects charger, Mac, and battery tiles with flat translucent bands. No gradients.
- Each band shows its wattage. There's no flowing animation.
- Band thickness and curves follow the power share. They animate for 0.5 seconds only when values change.
- Only bands charging the battery are green. Battery use and bands to the Mac are neutral.
- If power reads 0 on battery, as it can right after waking, the app shows Measuring and skips that record.

### 2.7 Settings

- The expanded panel's gear menu provides Watt Settings and Quit Watt.
- Language: System, Korean, English, German, or Japanese.
- Open at login.
- Restart automatically: reopens the app after a crash, but not after Quit Watt.
- Both launch options share one user LaunchAgent, removed when both are off.
- Only one copy of the app runs at a time.

### 2.8 Resource use

- Keep resource use minimal.
- Read battery values every 30 seconds, with power source changes applied immediately.
- Don't redraw when values are unchanged.
- Build the panel on open and release it on close.

### 2.9 Language

- Supports English, Korean, German, and Japanese.
- System mode uses the Mac's language if supported, and English otherwise.
- The panel applies a language change the next time it opens.

## 3. Out of scope

- Per-app power use (removed to avoid running `top`)
- Notifications
- Controlling charging or forcing discharge (no SMC writes)
- A root helper
- iPhone and iPad battery information
- Automatic Low Power Mode switching

## 4. Install and uninstall

- Install: move `Watt.app` from the DMG to Applications. No Terminal needed.
- History is stored in `~/Library/Application Support/Watt`. An older `data/history.csv` next to the app is copied on first launch.
- The app may leave its storage folder, `/etc/sudoers.d/watt-lowpower`, and `~/Library/LaunchAgents/local.watt.menubar.plist` on the system.
- Completely remove Watt deletes those items, moves the app to the Trash, and quits. It asks for an administrator password if the rule exists. Cancelling removes nothing.
- Dragging the app to the Trash leaves those items. The README lists the manual cleanup commands.
- `uninstall.sh` is for developers and also deletes the source folder.
- After moving the app, turn the launch options on again.

## 5. Verified behavior

| Item | Result |
|---|---|
| Level, power, cycles, capacity | Readable without admin rights |
| Battery temperature | Readable from SMC keys `TB0T` to `TB2T` on M5 |
| `pmset` without root | Rejected |
| Shortcuts for Low Power Mode | Failed, not used |
| `sudo pmset` with the rule | Works. Other `pmset` commands are rejected |
