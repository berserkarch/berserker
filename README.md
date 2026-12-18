<div align="center">
<img src="./assets/berserker/berserker-logo.svg" alt="Berserker" width="96" />

# Berserker

The desktop shell of [Berserk Arch](https://berserkarch.org).
</div>

Berserker is a Quickshell desktop shell, developed on i3 (X11) first. On
X11 it runs as a plain Quickshell config: the `berserker` binary only starts
Quickshell and passes commands to it, and features call standard
command-line tools.

## Running

Installed from the package, start it with `berserker`. On X11 that runs
Quickshell with the shell in `/usr/share/berserker`. From a checkout:

```sh
qs -p ~/Projects/berserker
# or, with the berserker binary: BERSERKER_SHELL=~/Projects/berserker berserker
```

Settings, data, state and cache are per user: `~/.config/berserker`,
`~/.local/share/berserker`, `~/.local/state/berserker` and
`~/.cache/berserker` (the XDG folders, so `XDG_*_HOME` overrides work).
Screenshots go to `~/Pictures/screenshot`.

Commands for keybindings go through Quickshell IPC, for example
`berserker run launcher` (the same as
`qs ipc -p /usr/share/berserker call berserker run launcher`).

On i3, start the shell from your i3 config and include the Berserker snippet:

```
exec --no-startup-id berserker
include /usr/share/berserker/assets/i3/berserker.conf
```

The package ships this snippet, a small part of an i3 config, in
`/usr/share/berserker/assets/i3/`. Only an i3 config that includes it reads
it, so it does nothing on other window managers. It doesn't start the shell
itself; it includes
`~/.config/berserker/i3-binds.conf`, which Berserker writes from Settings >
Binds and reloads i3 for. Only the shell's own shortcuts go there (launcher,
dashboard, overview, media, brightness...); window and workspace keys stay in
your i3 config, and keys it already binds are left out of the generated file.

On Berserk Arch you don't need any of this: the i3 edition
(`berserk-config-i3wm`) depends on Berserker and its shared i3 config already
starts it and includes the snippet.

### Default shortcuts

These are the shell's own keys; i3 keeps window and workspace keys.

| Key | Action |
|-----|--------|
| Super (tap) | Launcher |
| Super+D | Dashboard |
| Super+S | Tools |
| Super+Shift+S | Region screenshot |
| Super+Shift+V | Clipboard history |
| Super+BackSpace | Power menu |
| Super+Period / Super+Comma | Emoji picker / Wallpapers |
| Super+Shift+B | Show or hide the bar |
| Super+Shift+A | Lens: search a screen region with Google Lens (uploads it to uguu.se) |
| Super+Alt+B / Super+Ctrl+Alt+B | Restart / quit the shell |
| Media, volume and brightness keys | Handled by the shell, with an OSD |

Change them in Settings > Binds. A key your i3 config already binds is left
out of the generated file and marked in that panel (on the stock Berserk Arch
config: Super+Tab for the overview, Super+L for the lock screen and
Super+Shift+C for settings).

## Defaults and presets

Two presets ship with the shell: **Berserker Default** (solid bar at the
bottom, square screen corners, Tokyo Night) and **Liquid Glass**. On a user's
first start, Berserker Default is copied into `~/.config/berserker/config/`;
after that the files are the user's own. Package upgrades update the shell's
code and the presets, but never a user's settings, so a changed default only
reaches new users (or users who apply the preset again).

## What works on X11

- Bar (bottom by default): workspaces, open windows in the middle, tray
  (icons start in the overflow arrow; drag them onto the bar to pin them),
  CPU/RAM/storage gauges, battery, clock with date (12-hour by default)
- Dock with pinned and open apps
- Lock screen with `i3lock-color`, styled from the theme colours (solid
  background, no blur, so it's instant in VMs). Plain `i3lock` falls back to
  a solid-colour lock.
- Idle and sleep without `xss-lock`: dim, lock, screen off and suspend on
  idle (`xprintidle`; caffeine pauses them), lock before suspend and lid
  close, and lock on `loginctl lock-session`
- App launcher, power menu, notifications (Berserker takes over from dunst,
  mako or any other daemon when it starts), media controls, volume/brightness OSD
- Clipboard history (`xclip`, `clipnotify`), region screenshots (`maim`)
- Wi-Fi panel (`nmcli`), Bluetooth panel (`bluetoothctl`)
- System monitor, night light (`gammastep`), caffeine (`xset`)
- Workspace overview, with a screenshot of each window taken when it was
  last on screen (`maim`); windows not seen yet show their app icon
- Weather in the bar clock and its popup (Open-Meteo; set `weather.location`
  to a city or "lat,lon", or leave it empty to locate by IP via ip-api.com)
- Package updates in the bar (repos via `checkupdates`, AUR via `yay`/`paru`),
  with the list in a popup and an "Update in terminal" button
- Network indicator with every interface address (ethernet, Wi-Fi, VPN,
  Docker), click to copy
- Tokyo Night colors by default (`theme.x11ColorPreset`)
- Wallpaper picker in the dashboard's Wallpapers tab: images from
  `theme.x11WallpaperDirs`, set with feh in fill/center/scale/tile mode. The
  choice is saved and re-applied when Berserker starts; Berserker never draws
  the wallpaper itself.

The animated/video wallpaper engine, wallpaper-based color schemes, desktop
icons, notes, game mode, power profiles, OCR/QR, the color picker, screen
recording, the webcam mirror and the Compositor settings section are left
out on X11.

## Dependencies

Quickshell, plus: `xdotool`, `xorg-xprop`, `xorg-xwininfo`, `wmctrl`,
`xclip`, `clipnotify`, `maim`, `imagemagick`, `xprintidle`, `brightnessctl`,
`networkmanager`, `libpulse` (`pactl`), `gammastep`, `i3lock`, and the
fonts `ttf-roboto` and `ttf-nerd-fonts-symbols-mono`. `snixembed` lets
legacy XEmbed tray icons show up. The full list is in `packages.txt`; every
package is in the official Arch repos. The Phosphor icon font has no repo
package, so it's bundled in `assets/fonts/phosphor` (MIT license).

## Packaging

Berserker ships as an Arch package in `berserkarch-core`
(`packaging/arch/PKGBUILD`). `make pkg` builds it from the working tree into
`dist/`; `make pkg-sign` does the same and signs it with your GPG key. The
PKGBUILD builds from that local tarball, never from a download. Raise
`pkgrel` (or `pkgver`) for every release, or `pacman -Syu` won't offer it. `make install` (with `DESTDIR`
and `PREFIX`) installs `/usr/bin/berserker` and the shell in
`/usr/share/berserker`. The `berserker` binary is built from `backend/` (Go,
vendored modules, so it builds offline). On Wayland it's the shell's daemon;
on X11 it only starts Quickshell and passes commands to it. Wayland sessions
also need `berserkerctl`, Berserker's compositor tool, which lives in its own
repository.

## Logo

The dragon logo in `assets/berserker/` is the BerserkArch logo, from the
`berserk-wallpapers` package (GPL-3.0,
https://gitlab.com/berserkarch/berserk-packages/berserk-core-src/berserk-wallpapers).

## License

AGPL-3.0-or-later; see `LICENSE`. Copyright (C) 2026 the Berserk Arch
contributors. Credits for the original code and bundled assets are in
`CREDITS.md`.
