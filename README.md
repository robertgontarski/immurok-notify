<p align="center">
  <img src="assets/banner.svg" alt="immurok-notify: a menu bar status dot, a sound and a notification when your immurok connects or disconnects" width="100%">
</p>

# immurok-notify

A tiny macOS menu bar agent that tells you when your [immurok](https://github.com/immurok/immurok) fingerprint authenticator connects to this Mac or disconnects from it.

immurok can be bound to two computers and moved between them with one touch, which makes it easy to lose track of which machine currently has the device. immurok-notify makes it obvious:

- **Menu bar icon** with a status dot: green while the device is connected, red while it is not.
- **Sound** on every change: `Glass` on connect, `Basso` on disconnect.
- **Notification** naming the Mac the device connected to or disconnected from.

This is an unofficial companion and is not affiliated with the immurok project.

## Requirements

- macOS with the Swift compiler (`xcode-select --install` is enough)
- An immurok device paired with this Mac
- Optional: the immurok app in `/Applications`, which the menu bar glyph is borrowed from

## Install

```sh
git clone https://github.com/robertgontarski/immurok-notify.git
cd immurok-notify
./install.sh
```

The script compiles `immurok-notify.swift` to `~/.local/bin/immurok-notify` and registers it as a LaunchAgent for the current user, so it starts at login and is restarted if it exits. Run the script again after pulling changes or editing the source.

## Uninstall

```sh
./uninstall.sh
```

This stops the agent and removes the binary and the LaunchAgent plist. The log file is left in place.

## How it works

The agent subscribes to IOKit notifications for `IOHIDDevice` services and watches for devices whose product name starts with `immurok`. Because it only reads the IORegistry and never opens the device, it does not need the Input Monitoring permission.

Devices that are already connected when the agent starts set the initial state without a sound or a notification. After that, the first matching device to appear triggers the connect announcement and the last one to disappear triggers the disconnect announcement.

The icon is drawn by hand rather than as a template image, because the status dot has its own colour. It is redrawn whenever the menu bar switches between a light and a dark appearance.

## Configuration

There is no settings file. Edit the constants at the top of `immurok-notify.swift` and run `./install.sh` again:

| Constant | Default | Purpose |
| --- | --- | --- |
| `namePrefix` | `immurok` | Product name prefix to watch for, matched case-insensitively |
| `connectSound` | `/System/Library/Sounds/Glass.aiff` | Sound played on connect |
| `disconnectSound` | `/System/Library/Sounds/Basso.aiff` | Sound played on disconnect |
| `appPath` | `/Applications/immurok.app` | App opened from the menu, and the source of the glyph |
| `showGlyph` | `true` | `true` draws the immurok glyph with the dot in its corner. `false` draws the dot alone, to sit next to the original immurok icon |

If the immurok app is not installed, the icon falls back to the dot alone.

## Files

| Path | Purpose |
| --- | --- |
| `~/.local/bin/immurok-notify` | Compiled binary |
| `~/Library/LaunchAgents/pl.local.immurok-notify.plist` | LaunchAgent definition |
| `~/Library/Logs/immurok-notify.log` | Start, connect and disconnect events |

## Troubleshooting

- **No notification appears.** Notifications are sent through `osascript`, so macOS attributes them to Script Editor. Allow them in System Settings → Notifications → Script Editor.
- **No icon in the menu bar.** Check that the agent is running with `launchctl print gui/$(id -u)/pl.local.immurok-notify` and read the log for errors.
- **Nothing happens on connect.** Confirm the device shows up under the expected name: `ioreg -r -c IOHIDDevice | grep '"Product"'`.
