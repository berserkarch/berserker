<div align="center">
<img src="./assets/berserker/berserker-logo.svg" alt="Berserker" width="96" />

# Berserker

The desktop shell of [Berserk Arch](https://berserkarch.org).
</div>

Berserker is the bar, dock, launcher, dashboard, notifications, OSD and lock
screen of Berserk Arch's **i3 edition** and **Hyprland edition**. It's a Quickshell shell: the `berserker` binary just starts Quickshell
and passes commands to it, and the features wrap standard command-line
tools (`feh` or `awww`, `maim` or `grim`, `xclip` or `wl-clipboard`, ...)
instead of reimplementing them.

## On Berserk Arch

There's nothing to set up. Choose **i3** or **Hyprland** in the installer
(falconia), or on an installed system run one of:

```sh
sudo pacman -S berserk-config-i3wm
sudo pacman -S berserk-config-hyprland
```

Both editions depend on Berserker. On Hyprland (`berserk-config-hyprland`
0.3.0 or newer) the edition starts it and loads its binds; see
[Hyprland](#hyprland). The i3 edition and its shared i3 config
(`/usr/share/berserkarch/configs/i3/`) starts the shell and loads its
shortcuts. A new user's `~/.config/i3/config` is a single `include` of those
defaults with room for their own settings below it, so package upgrades keep
reaching them. Keep that include line.

Berserker is updated with `pacman -Syu` like any other package. Upgrades
change the shell's code and presets, never your settings.

Only the i3 edition ships Berserker so far. The other desktops (Hyprland,
XFCE, KDE, GNOME, dwm) keep their own panels; see [Hyprland](#hyprland).

## With your own i3 config

If your `~/.config/i3/config` doesn't include the Berserk Arch defaults (or
you're on another Arch-based system with the `berserker` package), add these
two lines to it:

```
exec --no-startup-id berserker
include /usr/share/berserker/assets/i3/berserker.conf
```

The first starts the shell (starting it twice is harmless: the second one
exits). The second loads `~/.config/berserker/i3-binds.conf`, which Berserker
writes from **Settings > Binds** and reloads i3 for. Don't also start
another bar, dunst or `xss-lock`: Berserker is the notification server, and
it locks on idle, before suspend and on `loginctl lock-session`.

On other X11 window managers, start `berserker` from their autostart and
bind `berserker run <command>` (see [Commands](#commands)) with their own key
syntax or `sxhkd`.

## Shortcuts

These are the shell's own keys. Window and workspace keys stay in the i3
config.

| Key | Action |
|-----|--------|
| Super (tap) | Launcher |
| Super+D | Dashboard |
| Super+S | Tools (screenshots, Lens) |
| Super+Shift+S | Region screenshot |
| Super+Shift+A | Lens: search a screen region with Google Lens (uploads it to uguu.se) |
| Super+Shift+V | Clipboard history |
| Super+Period / Super+Comma | Emoji picker / Wallpapers |
| Super+T / Super+N | tmux sessions / Notes (launcher tabs) |
| Super+Tab | Workspace overview |
| Super+L | Lock screen |
| Super+BackSpace | Power menu |
| Super+Shift+C | Settings |
| Super+Shift+B | Show or hide the bar |
| Super+Alt+B / Super+Ctrl+Alt+B | Restart / quit the shell |
| Media, volume and brightness keys | Handled by the shell, with an OSD |

Change them in **Settings > Binds**. A key your i3 config already binds wins
and is left out of Berserker's file; the Binds panel marks it. On the stock
Berserk Arch config that's Super+Tab, Super+L and Super+Shift+C, so the
overview, lock screen and settings are reached from the bar and dashboard
until you give them other keys.

## Commands

On X11 and Hyprland, `berserker` takes these commands:

| Command | Does |
|---------|------|
| `berserker` | Start the shell (once per session) |
| `berserker run <command>` | Open a part of the shell: `launcher`, `dashboard`, `tools`, `screenshot`, `lens`, `clipboard`, `emoji`, `wallpapers`, `tmux`, `notes`, `overview`, `powermenu`, `config`, `brightness-up`, `brightness-down`, ... |
| `berserker toggle bar` | Show or hide the bar |
| `berserker lock` | Lock the screen |
| `berserker reload` / `berserker quit` | Restart / stop the shell |
| `berserker screen on\|off` | Turn the screens on or off |

More in `berserker --help`:

| Command | What it does |
|---------|--------------|
| `berserker brightness 40` / `+5` / `-5` | Set or change brightness, with the OSD |
| `berserker wallpaper <file> [-scheme <name>] [-monitor <name>]` | Set the wallpaper (and take the colours from it), or only one monitor's |
| `berserker preset [-l\|"Name"]` | List or apply a preset |
| `berserker install i3\|hyprland` | Add Berserker's binds file to the window manager's config (`remove` takes it out) |
| `berserker suspend` | Suspend |

## Settings and files

Everything is per user, in the XDG folders (`XDG_*_HOME` overrides work):
settings in `~/.config/berserker`, data such as clipboard history in
`~/.local/share/berserker` (notes in `~/.local/share/berserker-notes`),
plus `~/.local/state/berserker` and `~/.cache/berserker`. Screenshots go to `~/Pictures/screenshot`.

Two presets ship with the shell: **Berserker Default** (solid bar and dock at
the bottom, 24-hour clock, square screen corners, Tokyo Night) and **Liquid
Glass**. On a user's first start, Berserker Default is copied into
`~/.config/berserker/config/`, and from then on the files are the user's own.
A changed default therefore only reaches new users, or users who apply the
preset again in Settings.

## What works on X11

- Bar: workspaces, open windows, tray (icons start in the overflow arrow;
  drag them onto the bar to pin them), CPU/RAM/storage gauges, battery,
  clock with date
- Dock with pinned and open apps
- Launcher with tabs for apps, clipboard history, emoji, tmux sessions and
  notes
- Notifications (Berserker takes over from dunst, mako or any other daemon
  when it starts), media controls, volume and brightness OSD
- Lock screen with `i3lock-color`, styled from the theme colours (solid
  background, no blur, so it's instant in VMs). Plain `i3lock` falls back to
  a solid-colour lock.
- Idle and sleep: dim, lock, screen off and suspend on idle (`xprintidle`;
  caffeine pauses them), lock before suspend and on lid close
- Region screenshots (`maim`, `slop`) and Lens
- Wi-Fi panel (`nmcli`), Bluetooth panel (`bluetoothctl`)
- System monitor, night light (`gammastep`), caffeine (`xset`)
- Workspace overview, with a screenshot of each window taken when it was
  last on screen; windows not seen yet show their app icon
- Weather in the bar clock and its popup (Open-Meteo; set `weather.location`
  to a city or "lat,lon", or leave it empty to locate by IP via ip-api.com)
- Package updates in the bar (repos via `checkupdates`, AUR via `yay`/`paru`),
  with the list in a popup and an "Update in terminal" button
- Network indicator with every interface address (ethernet, Wi-Fi, VPN,
  Docker), click to copy
- Wallpaper picker in the dashboard: images from `theme.x11WallpaperDirs`,
  set with `feh` in fill/center/scale/tile mode, and re-applied when the
  shell starts. With more than one monitor, the "this monitor" toggle gives
  the focused monitor its own wallpaper (not in tile mode, which `feh`
  spreads over all monitors). Berserker never draws the wallpaper itself.
  Colours can come from the wallpaper (`matugen`) or from a colour preset.
- Tools menu: screen recording (`gpu-screen-recorder`; needs a GPU), OCR
  (`tesseract`), QR codes (`zbarimg`), colour picker (`xcolor`) and the
  webcam mirror
- Power profiles (`powerprofilesctl`, with `power-profiles-daemon`) and game
  mode

Left out on X11: animated GIF wallpapers (`feh` shows only their first
frame; on Hyprland `awww` plays them), desktop icons, the calculator action
and the Compositor settings section (i3's look comes from
`berserk-config-i3wm`). Video wallpapers aren't offered anywhere: neither
tool plays video.

## Hyprland

Hyprland is the only Wayland target. It was first run on a real Hyprland
0.57 session on 2026-12-19, and most of the checklist in
`docs/hyprland-testing.md` passes; `TODO.md` lists what's left. Berserker runs there the way it does on i3, with the same look:
plain Quickshell, window and workspace state from Quickshell's Hyprland
module, and existing tools doing the work: `grim` (screenshots),
`wl-clipboard` (clipboard), `wtype` (emoji), `awww` (wallpaper, including
animated GIFs), `hyprsunset` (night light), `hyprpicker` (colour picker).
The lock screen is Berserker's own (`WlSessionLock` with PAM), so neither
`hyprlock` nor `hypridle` is needed.

Berserker writes its binds and the look from Settings > Compositor to
`~/.config/berserker/hyprland.lua`. Berserk Arch's Hyprland edition
(`berserk-config-hyprland` 0.3.0 or newer) starts Berserker in place of
waybar, dunst and cliphist and loads that file from its shared config, so
there's nothing to set up. With your own Hyprland config, start `berserker`
from it and run `berserker install` (it detects Hyprland or i3) to add the
line that loads the file to `~/.config/hypr/hyprland.lua`; don't run dunst
or `cliphist` alongside it. Other Wayland compositors aren't supported.

## Dependencies

Required, all from the official Arch repos: Quickshell with
`qt6-declarative`, `qt6-svg` and `qt6-multimedia`; X11 tools (`xorg-xprop`,
`xorg-xwininfo`, `xdotool`, `wmctrl`, `xorg-xset`, `xorg-xrandr`, `xclip`,
`clipnotify`, `xprintidle`); `maim`, `slop`, `imagemagick`, `feh`,
`brightnessctl`, `networkmanager`, `libpulse`, `gammastep`, `i3lock`,
`playerctl`, `libnotify`, `pacman-contrib`, `jq`; the tools menu's
`gpu-screen-recorder`, `tesseract` (+ `tesseract-data-eng`), `zbar`,
`matugen` and `xcolor`; Hyprland's `grim`, `wl-clipboard`, `wtype`, `awww`,
`hyprsunset` and `hyprpicker`; and the fonts `ttf-roboto`,
`ttf-iosevka-nerd` and `ttf-nerd-fonts-symbols-mono`. One package serves
both editions, so i3 users also get the small Hyprland tools. The full
list, with what each is for, is in `packages.txt`.

`i3lock-color` (shipped by Berserk Arch, also in chaotic-aur) provides
`i3lock` and gives the themed lock screen. Optional: `snixembed` (legacy
XEmbed tray icons), `bluez`/`bluez-utils`/`blueman` (Bluetooth),
`nm-connection-editor`, `pavucontrol`, `easyeffects`, `ddcutil` (external
monitor brightness), `tmux`, `wireplumber`, `power-profiles-daemon` (power
profile switcher; conflicts with `tlp`) and other `tesseract-data-*`
languages for OCR.

Screen recording encodes on the GPU through VA-API, which needs your GPU's
driver (`intel-media-driver` for recent Intel, `libva-mesa-driver` for AMD).
Without one it falls back to CPU encoding, which works but costs more CPU.

The Phosphor icon font has no repo package, so it's bundled in
`assets/fonts/phosphor` (MIT license).

## Development

Read `AGENTS.md` first: it has the project's rules and a map of the code.

Berserker is the default shell of both Berserk Arch editions, so changes must
not break either one. Most code is shared between i3 and Hyprland: check a
change on both sessions, keep users' config files loading after an upgrade
(migrate, don't rename or drop keys), and keep the `berserker` commands, IPC
targets and the binds files the editions load stable. Breaking changes need
the maintainer's OK first; `AGENTS.md` (STABILITY) has the details and the
checks to run.

```sh
make run          # build the berserker binary and run the shell from this checkout
make vet          # go vet (also `make lint`)
cd backend && go test ./...
```

`qs -p <checkout>` or `BERSERKER_SHELL=<checkout> berserker` also run a
checkout. `berserker` looks for the shell in this order: `BERSERKER_SHELL`,
next to the binary, the current directory, `~/.local/src/berserker`, then
`/usr/share/berserker`. So running `berserker` inside a checkout, or with a
clone in `~/.local/src/berserker`, starts that code rather than the
installed shell.

The `berserker` binary is built from `backend/` (Go, vendored modules, so it
builds offline). It is only a launcher and command line: it starts Quickshell
once and passes commands to it through Quickshell's IPC. There is no
background daemon.

## Packaging

Berserker is published as the `berserker` package in `berserkarch-core`
(`packaging/arch/PKGBUILD`). `make pkg` builds it from the working tree into
`dist/`; `make pkg-sign` does the same and signs it with the GPG key set in
`makepkg.conf`. The PKGBUILD builds from that local tarball, never from a
download. A release with code changes raises the version (`version` and
`pkgver`, with `pkgrel` back to 1); a packaging-only change raises `pkgrel`.
Without either, `pacman -Syu` won't offer it. `make install` (with `DESTDIR` and `PREFIX`) installs
`/usr/bin/berserker` and the shell in `/usr/share/berserker`.

## Logo

The dragon logo in `assets/berserker/` is the BerserkArch logo, from the
`berserk-wallpapers` package (GPL-3.0,
https://gitlab.com/berserkarch/berserk-packages/berserk-core-src/berserk-wallpapers).

## License

AGPL-3.0-or-later; see `LICENSE`. Copyright (C) 2026 the Berserk Arch
contributors. Credits for the original code and bundled assets are in
`CREDITS.md`.
