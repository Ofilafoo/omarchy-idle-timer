# Idle Timer

Idle Timer is an Omarchy Quattro bar widget for choosing when the screensaver and lock screen start, temporarily keeping the computer awake, and starting either screen action immediately.

## Features

- Choose a screensaver delay from 1 to 60 minutes, including common presets.
- Set the lock delay automatically to twice the selected screensaver delay.
- Pause idle automation for 30 minutes, 1 hour, 2 hours, or indefinitely.
- Restore the screensaver setting that was active before Stay Awake.
- Enable or disable idle detection and the screensaver from the panel.
- Start the screensaver or lock the session immediately.
- See a live idle countdown and Stay Awake status.

## Requirements

- Omarchy Quattro with `omarchy-shell` and Quickshell
- `bash`, `jq`, `flock` (from util-linux), and a systemd user session
- `systemctl`, `systemd-run`, `omarchy-toggle`, `omarchy-toggle-enabled`, and `omarchy-launch-screensaver`

These are normally present on an up-to-date Omarchy installation. The plugin needs no root privileges and makes no network requests while running.

## Installation

Run:

```bash
omarchy plugin add https://github.com/Ofilafoo/omarchy-idle-timer.git --enable
```

Installing or enabling the plugin does not change idle, lock, screensaver, or Stay Awake settings. Configuration changes occur only after you use a control in the widget.

## Enable and position the widget

The manifest requests the right side of the bar by default. To enable it later or explicitly move it to the right:

```bash
omarchy plugin enable io.github.ofilafoo.idle-timer
omarchy bar move io.github.ofilafoo.idle-timer --section right
```

## Using the widget

Left-click the bar icon to open or close the panel. Right-click toggles idle detection. The mouse wheel changes the screensaver delay in five-minute steps.

In the open panel you can use the pointer or the keyboard: `j`/`k` moves between controls, `h`/`l` adjusts a value, Enter selects, and Escape closes the panel. A delay may also be entered directly from 1 to 60 minutes.

## Screensaver and lock timing

Choosing a screensaver delay updates exactly these fields in `~/.config/omarchy/shell.json`:

- `.idle.screensaver`: the selected delay in seconds
- `.idle.lock`: twice the selected screensaver delay, also in seconds

For example, choosing 15 minutes sets the screensaver to 900 seconds and lock to 1800 seconds. The update is atomic and preserves the existing file permissions. No other `shell.json` fields are changed.

The Screensaver switch controls Omarchy's existing `screensaver-off` toggle. Turning only the screensaver off does not remove the configured lock delay. Turning idle detection off uses indefinite Stay Awake and pauses both idle-driven actions until resumed.

## Stay Awake modes

The 30-minute, 1-hour, and 2-hour buttons temporarily disable idle-driven screensaver and lock behavior. A transient systemd user timer restores the previous screensaver setting when time expires. Turning idle detection off provides the indefinite mode; turn it on again to resume.

Starting another Stay Awake period replaces the previous timer while retaining the setting that existed before the first period. Operations are serialized to make rapid repeated actions safe.

## Start now

`Screensaver` immediately runs Omarchy's screensaver action. `Lock now` immediately locks the session. These buttons do not change the configured delays.

## Files and settings used

Idle Timer uses the following user-owned state while Stay Awake is active:

- `~/.local/state/omarchy/io.github.ofilafoo.idle-timer/stay-awake-until` — the end time for a temporary period
- `~/.local/state/omarchy/io.github.ofilafoo.idle-timer/previous-screensaver-state` — whether the screensaver was enabled before Stay Awake
- `~/.local/state/omarchy/io.github.ofilafoo.idle-timer/locks/operation.lock` — prevents overlapping Stay Awake and cleanup actions
- `~/.local/state/omarchy/io.github.ofilafoo.idle-timer/locks/shell-config.lock` — serializes timing changes
- `~/.local/state/omarchy/io.github.ofilafoo.idle-timer/operation.lock` — retained as a compatibility lock for processes started before an update
- `~/.local/state/omarchy/indicators/stay-awake` — Omarchy's shared Stay Awake indicator; the plugin removes it only when it owns the associated saved state
- `~/.local/state/omarchy/toggles/screensaver-off` — Omarchy's standard toggle state, managed through `omarchy-toggle`

Temporary periods use the uniquely named transient user units `omarchy-idle-timer-io-github-ofilafoo.timer` and `omarchy-idle-timer-io-github-ofilafoo.service`. No system-wide unit is installed.

## Updating

```bash
omarchy plugin update io.github.ofilafoo.idle-timer
```

## Safe removal

End any active Stay Awake period and restore its previous screensaver state before removing the plugin:

```bash
~/.config/omarchy/plugins/io.github.ofilafoo.idle-timer/cleanup
omarchy plugin remove io.github.ofilafoo.idle-timer
```

`cleanup` is safe to run more than once. It stops only this plugin's transient user units and removes only state owned by this plugin. If no saved previous state exists, it leaves the current screensaver setting and the shared indicator unchanged.

The empty files in the `locks` directory intentionally remain after cleanup. Keeping their inodes stable prevents concurrent processes from bypassing serialization. They can be removed with the plugin state directory only after the plugin has been removed and no plugin process is running.

## Development and validation

Automated tests use a temporary `HOME` and controlled command doubles; they do not change the current user's Omarchy state:

```bash
tests/test.sh
omarchy plugin validate .
```

Project architecture and contribution rules are documented in [ARCHITECTURE.md](ARCHITECTURE.md) and [CONTRIBUTING.md](CONTRIBUTING.md). Report sensitive vulnerabilities as described in [SECURITY.md](SECURITY.md).

## Troubleshooting

- If the widget is missing, run `omarchy plugin enable io.github.ofilafoo.idle-timer`, then move it with the bar command above.
- If the panel does not refresh, run `omarchy restart shell`.
- If a timing change fails, confirm that `~/.config/omarchy/shell.json` exists and is valid JSON and that `jq` is installed.
- If a temporary Stay Awake period does not expire, check `systemctl --user status omarchy-idle-timer-io-github-ofilafoo.timer`, then run `cleanup`.
- If Stay Awake cannot be started, confirm that the systemd user session is available and `systemd-run --user` works.

## Security and privacy

The runtime scripts do not use `sudo`, require root access, or contact the network. They validate input, quote paths, write configuration atomically, and confine cleanup to the files and user units listed above. The installation command downloads the public repository from GitHub.

## Marketplace

Category: System. Tags: Bar, Power management, Quickshell.

## License

Idle Timer is released under the [MIT License](LICENSE). Copyright © 2026 FelixS.
