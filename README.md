# SUB/WAVE for Omarchy

Host your own [SUB/WAVE](https://www.getsubwave.com) radio station on your
Omarchy machine and run it from the bar. The plugin installs the station, shows
whether it is on air, plays it, and takes it public when you want listeners.

![SUB/WAVE station panel in Omarchy](preview.png)

## What is SUB/WAVE?

SUB/WAVE is a self-hosted internet radio station. An AI DJ picks music from
your library and talks between tracks, and everyone tuned in hears the same
live broadcast. The station runs in Docker, which Omarchy already ships.

Your station is private by default: only this machine and your home network
can reach it. Going public is one button, and so is going private again.

## Install

```bash
sudo pacman -S --needed curl jq mpv mpv-mpris socat wl-clipboard
omarchy plugin add https://github.com/getsubwave/omarchy-subwave.git --enable
```

Then click the SUB/WAVE mark in the bar and choose **INSTALL SUB/WAVE**. A
terminal opens and runs the official installer
(`curl -fsSL https://cli.getsubwave.com | sh`), which installs the `subwave`
CLI, creates the station in `~/subwave` and starts it. When it finishes, open
the panel again and choose **FINISH SETUP** to connect your music and pick how
the DJ thinks and speaks. There is a demo library if you only want to try it.

The plugin needs a `subwave` CLI that has `status --json` and `tunnel`. If
yours is older, the panel offers **UPDATE CLI**.

## The panel

Left click the bar mark to open it.

| Button | What it does |
| --- | --- |
| START STATION / STOP STATION | Runs `subwave start` or `subwave stop` in a terminal. Stopping asks first. |
| LISTEN / STOP LISTENING | Plays your station through MPV, with media keys and the `omarchy.media` widget |
| ADMIN ↗ | Opens the admin console: queue, personas, shows, settings |
| PLAYER ↗ | Opens the web player |
| GO PUBLIC / MAKE PRIVATE | Runs `subwave tunnel` in a terminal |
| COPY ADDRESS | Copies the public address while the station is public |

Enter runs the main action. Escape closes the panel.

Anything that changes the station runs in a terminal window, so you can see
what it did. The window stays open until you press a key.

### The bar

| Input | Action |
| --- | --- |
| Left click | Open or close the panel |
| Middle click | Listen to your station, or pause it |
| Right click | Stop listening |
| Mouse wheel | Change volume in 5% steps |

The mark is bright while your station is on air and dim while it is not. Hover
for the current track and listener count.

## Going public

**GO PUBLIC** puts the station on the internet through a
[Cloudflare Tunnel](https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/).
You do not open a port or change your router. There are two ways:

- **Quick tunnel.** A temporary `trycloudflare.com` address with no account.
  The address changes every time the tunnel starts. Use it to share the
  station with a friend for an evening.
- **Your own domain.** A permanent address, such as
  `https://radio.example.com`. You create a tunnel in the Cloudflare dashboard
  and paste its token once. It comes back after a reboot. This is the one to
  submit to the [station directory](https://www.getsubwave.com/stations).

While the station is public, everything on it is public, including the admin
console behind your admin password. **MAKE PRIVATE** stops the tunnel.

A station on a laptop goes off air when the laptop sleeps.

## Listening elsewhere

This plugin plays only the station on this machine. To listen to other
stations, use the [SUB/WAVE desktop player](https://github.com/getsubwave/subwave-desktop/releases/latest)
or the iOS and Android apps.

## Data and privacy

The plugin talks to two things, both local: the `subwave` CLI
(`subwave status --json`) and your station's own
`http://localhost:7700/api/now-playing`. It makes no other network request. The
installer and the tunnel run only when you press their buttons.

Station status is treated as data. Only a loopback address is ever played or
opened, only a plain `https://host` address is ever copied, and nothing from
the status is run as a command.

Volume and the last known station state are stored in:

```text
${XDG_DATA_HOME:-~/.local/share}/omarchy-subwave/
```

Player sockets, status, PID identity and logs live in:

```text
$XDG_RUNTIME_DIR/omarchy-subwave/
```

## Remove

```bash
~/.config/omarchy/plugins/getsubwave.radio/subwave-player stop
omarchy plugin remove getsubwave.radio
```

Removing the plugin leaves your station running. To remove the station too,
run `subwave uninstall`; it keeps your settings unless you add `--purge`.

## Troubleshooting

```bash
~/.config/omarchy/plugins/getsubwave.radio/subwave-host status | jq .
~/.config/omarchy/plugins/getsubwave.radio/subwave-host pulse | jq .
~/.config/omarchy/plugins/getsubwave.radio/subwave-player status | jq .
subwave doctor
```

`{"cli":false}` from `subwave-host status` means the shell cannot find the
`subwave` binary. The helper uses `SUBWAVE_CLI` when it is set, and otherwise
looks in `/usr/local/bin` (where the installer puts it), then on `PATH`, then in
`~/.local/bin` and `/usr/bin`. A `subwave` that resolves to the SUB/WAVE desktop
player (`subwave-desktop`) is skipped, since running it opens the player window.

MPV diagnostics are written to `$XDG_RUNTIME_DIR/omarchy-subwave/mpv.log`. If
the bar does not pick up a plugin change, run:

```bash
omarchy-shell shell rescanPlugins
```

## Development

```bash
./tests/run
omarchy plugin validate .
qmllint -I /usr/share/omarchy/shell BarWidget.qml StationPanel.qml
```

The tests use temporary XDG directories and fake `subwave`, terminal, network
and player boundaries. They never start a station or a tunnel. The QML checks
need an Omarchy installation, because they import the installed shell
components.

## License

MIT
