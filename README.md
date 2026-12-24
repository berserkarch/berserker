<div align="center">
<img src="./assets/berserker/berserker-logo.svg" alt="Berserker" width="96" />

# Berserker

The default desktop shell of [Berserk Arch](https://berserkarch.org).
</div>

Berserker is the bar, dock, launcher, dashboard, notifications, clipboard
history, OSD, lock screen and idle handling of Berserk Arch. It ships by
default with both of Berserk Arch's tiling editions:

- **i3** (X11), through `berserk-config-i3wm`
- **Hyprland** (Wayland), through `berserk-config-hyprland` 0.3.0 or newer

Pick either one in the installer (falconia) and Berserker is your desktop
from the first login, with nothing to set up. The two look and behave the
same: same presets, same shortcuts, same settings.

Under the hood it's a [Quickshell](https://quickshell.org) shell. The
`berserker` binary only starts Quickshell and passes commands to it, and
every feature wraps a standard command-line tool (`feh` or `awww`, `maim` or
`grim`, `xclip` or `wl-clipboard`, ...) instead of reimplementing it. There's
no background daemon, and every dependency comes from the official Arch
repos.

## Contents

- [Features](#features)
- [On Berserk Arch](#on-berserk-arch)
- [With your own config](#with-your-own-config)
- [Shortcuts](#shortcuts)
- [Commands](#commands)
- [Settings, presets and files](#settings-presets-and-files)
- [Platform notes](#platform-notes)
- [Dependencies](#dependencies)
- [Development](#development)
- [Packaging](#packaging)

## Features

On both i3 and Hyprland:

- **Bar**: workspaces, open windows, tray (icons start in the overflow
  arrow; drag them onto the bar to pin them), CPU/RAM/storage gauges,
  battery, network addresses (ethernet, Wi-Fi, VPN, Docker; click to copy),
  package updates and a clock with weather
- **Dock** with pinned and open apps
- **Launcher** with tabs for apps, clipboard history (with pins and
  aliases), emoji, tmux sessions and notes
- **Dashboard**: quick controls, Wi-Fi and Bluetooth panels, audio (with
  EasyEffects presets), system monitor, wallpapers, notes and settings
- **Notifications** with history. Berserker is the notification server, and
  takes over from dunst, mako or any other daemon when it starts.
- **OSD** for volume and brightness, media controls
- **Lock screen**, plus idle handling: dim, lock, screen off and suspend on
  idle, lock before suspend and on lid close; caffeine pauses all of it
- **Workspace overview** with window previews
- **Tools menu**: region screenshots, Google Lens search, screen recording,
  OCR, QR codes, colour picker and a webcam mirror
- **Wallpapers** per monitor, with the colour scheme taken from the
  wallpaper (`matugen`) or from a colour preset. Berserker sets wallpapers
  with `feh` or `awww` and never draws them itself.
- **Night light**, power profiles and hack mode (a lighter shell, on by default in
  virtual machines; `berserker run hackmode` switches it)
- **Weather** in the bar clock and its popup (Open-Meteo)
- **Package updates** in the bar (repos via `checkupdates`, AUR via
  `yay`/`paru`), with the list in a popup and an "Update in terminal" button

The tools each platform uses are listed under
[Platform notes](#platform-notes).

## On Berserk Arch

### New installs

Choose **i3** or **Hyprland** on falconia's desktop step. Both editions pull
in Berserker and start it at login.

### Existing installs

Install the edition you want (it depends on Berserker):

```sh
sudo pacman -S berserk-config-i3wm       # i3
sudo pacman -S berserk-config-hyprland   # Hyprland
sudo pacman -S berserk-config-xfce       # XFCE
```

On your own setup, install `berserker-x11` (X11) or `berserker-wayland`
(Hyprland); each pulls in `berserker` itself.

- **i3**: the shared i3 config in `/usr/share/berserkarch/configs/i3/`
  starts Berserker and loads its shortcuts. A new user's
  `~/.config/i3/config` is a single `include` of those defaults with room
  for your own settings below it, so package upgrades keep reaching you.
  Keep that include line.
- **Hyprland**: the shared config in
  `/usr/share/berserkarch/configs/hyprland/` starts Berserker and loads its
  shortcuts and look from `~/.config/berserker/hyprland.lua`. Your own
  settings go in `~/.config/hypr/hyprland.lua`, below its `require` line,
  and win over the defaults.

Upgrading `berserk-config-hyprland` from before 0.3.0 switches the Hyprland
edition from waybar, dunst and cliphist to Berserker at your next login.
Your old waybar and dunst configs are left in your home, but they're no
longer started.

Berserker is updated with `pacman -Syu` like any other package. Upgrades
change the shell's code and presets, never your settings.

The other desktops (XFCE, KDE Plasma, GNOME, dwm) keep their own panels.

## With your own config

### i3

If your `~/.config/i3/config` doesn't include the Berserk Arch defaults (or
you're on another Arch-based system with the `berserker` package), add these
two lines to it:

```
exec --no-startup-id berserker
include /usr/share/berserker/assets/i3/berserker.conf
```

The first starts the shell (starting it twice is harmless: the second one
exits). The second loads `~/.config/berserker/i3-binds.conf`, which Berserker
writes from **Settings > Binds** and reloads i3 for. `berserker install i3`
adds an include of that file for you (not the `exec` line), and
`berserker remove i3` takes it out.

### Hyprland

Start `berserker` from your config and run `berserker install hyprland`. It
adds the line that loads `~/.config/berserker/hyprland.lua` (Berserker's
binds and the look from Settings > Compositor) to the end of
`~/.config/hypr/hyprland.lua`. `berserker remove hyprland` takes it out. By
hand, the line is:

```lua
pcall(dofile, (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/berserker/hyprland.lua")
```

### Either way

Don't also run another bar, notification daemon (dunst, mako), clipboard
manager (`cliphist`), locker (`xss-lock`, `hyprlock`, `hypridle`) or
wallpaper setter at login. Berserker does all of these, and two of them
fight.

On other X11 window managers, start `berserker` from their autostart and
bind `berserker run <command>` (see [Commands](#commands)) with their own key
syntax or `sxhkd`. Hyprland is the only Wayland compositor supported.

## Shortcuts

These are the shell's own keys. Window and workspace keys stay in the window
manager's config.

| Key | Action |
|-----|--------|
| Super (tap) | Launcher |
| Super+D | Dashboard |
| Super+S | Tools (screenshots, Lens, recording, OCR, ...) |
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

Change them in **Settings > Binds**. A key your window manager's config
already binds wins and is left out of Berserker's file; the Binds panel
marks it. On the stock Berserk Arch configs that leaves these without a key
until you give them other ones in Settings > Binds:

| Edition | Keys the edition keeps | Reach these from the bar or dashboard |
|---------|------------------------|----------------------------------------|
| i3 | Super+Tab, Super+L, Super+Shift+C | Overview, lock screen, settings |
| Hyprland | Super+Tab, Super+L, Super+S, Super+Shift+S, media keys | Overview, lock screen, tools, region screenshot |

On Hyprland the edition binds the media, volume and brightness keys itself
(`wpctl`, `brightnessctl`, `playerctl`); volume changes still show
Berserker's OSD.

## Commands

On i3 and Hyprland, `berserker` takes these commands:

| Command | Does |
|---------|------|
| `berserker` | Start the shell (once per session) |
| `berserker run <command>` | Open a part of the shell: `launcher`, `dashboard`, `tools`, `screenshot`, `lens`, `clipboard`, `emoji`, `wallpapers`, `tmux`, `notes`, `overview`, `powermenu`, `config`, `brightness-up`, `brightness-down`, ... |
| `berserker toggle bar` | Show or hide the bar |
| `berserker lock` | Lock the screen |
| `berserker reload` / `berserker quit` | Restart / stop the shell |
| `berserker screen on\|off` | Turn the screens on or off |
| `berserker brightness 40` / `+5` / `-5` | Set or change brightness, with the OSD |
| `berserker wallpaper <file> [-scheme <name>] [-monitor <name>]` | Set the wallpaper (and take the colours from it), or only one monitor's |
| `berserker preset [-l\|"Name"]` | List or apply a preset |
| `berserker install [i3\|hyprland]` | Add Berserker's binds file to the window manager's config (`remove` takes it out); with no name it uses the current session |
| `berserker suspend` | Suspend |

The full list is in `berserker --help`.

## Settings, presets and files

Open **Settings** with Super+Shift+C, from the dashboard or with
`berserker run config`. Everything is per user, in the XDG folders
(`XDG_*_HOME` overrides work):

| Path | Holds |
|------|-------|
| `~/.config/berserker/` | Settings (`config/*.json`), your presets (`presets/`), and the generated `i3-binds.conf` or `hyprland.lua` |
| `~/.local/share/berserker/` | Data such as clipboard history |
| `~/.local/share/berserker-notes/` | Notes |
| `~/.local/state/berserker/` | Session state, such as the current wallpaper |
| `~/.cache/berserker/` | Generated colours and window previews |
| `~/Pictures/screenshot/` | Screenshots |

Two presets ship with the shell: **Berserker Default** (solid bar and dock at
the bottom, 24-hour clock, square screen corners, Tokyo Night) and **Liquid
Glass**. The shipped presets are never changed. The first time you change a
setting they hold, Berserker creates a preset of your own, such as "Berserker
Default (Custom)", and saves every later change into it. You can go back to a
shipped preset at any time without losing yours. While you're on a shipped
preset, you also get its updates; your own presets stay as you made them.
Creating a preset switches to it, and like any preset of yours it then follows
your changes. The wallpaper folders and scaling aren't part of a preset.

Weather locates you by IP (ip-api.com) unless you set `weather.location` to
a city or "lat,lon".

## Platform notes

The features are the same on both; the tools behind them differ:

| Feature | i3 (X11) | Hyprland (Wayland) |
|---------|----------|--------------------|
| Windows and workspaces | `xprop`, `xwininfo`, `xdotool`, `wmctrl` | Quickshell's Hyprland module |
| Screenshots, Lens, OCR, QR | `maim`, cropped with ImageMagick | `grim`, cropped with ImageMagick |
| Clipboard history | `xclip`, `clipnotify` | `wl-clipboard` |
| Emoji typing | `xdotool` | `wtype` |
| Wallpaper | `feh` (fill, center, scale, tile) | `awww` (also plays animated GIFs) |
| Night light | `gammastep` | `hyprsunset` |
| Colour picker | `xcolor` | `hyprpicker` |
| Lock screen | `i3lock-color`, styled from the theme colours | Berserker's own (`WlSessionLock` with PAM) |
| Idle | `xprintidle` | Quickshell's idle monitor |
| Window look (gaps, borders, rounding, blur) | `berserk-config-i3wm` | Settings > Compositor |

On i3, the lock screen has a solid background with no blur, so it's instant
in VMs; plain `i3lock` instead of `i3lock-color` gives a solid-colour lock.
The overview shows a screenshot of each window taken when it was last on
screen; windows not seen yet show their app icon. GIF wallpapers show only
their first frame with `feh`.

On Hyprland, Berserker needs neither `hyprlock` nor `hypridle`. Support was
first run on a real Hyprland 0.57 session on 2026-12-19; the checklist is in
`docs/hyprland-testing.md` and what's still open is in `TODO.md`.

Not offered anywhere: video wallpapers (neither `feh` nor `awww` plays
video) and desktop icons.

## Dependencies

Every dependency is in the official Arch repos; none comes from the AUR. The
package is split by session: `berserker` has the shell and the tools every
session uses, `berserker-x11` adds the X11 tools (i3, XFCE) and
`berserker-wayland` the Hyprland ones, so neither session installs the
other's. Install `berserker` plus the half for your session; the Berserk
Arch editions do that for you. `packages.txt` lists each package, what it's
for and which of the three pulls it in.

- **Shell**: `quickshell` (or `quickshell-git` from chaotic-aur),
  `qt6-declarative`, `qt6-svg`, `qt6-multimedia`, `syntax-highlighting`
- **Fonts**: `ttf-roboto`, `ttf-iosevka-nerd`, `ttf-nerd-fonts-symbols-mono`;
  the Phosphor icon font has no repo package, so it's bundled in
  `assets/fonts/phosphor` (MIT)
- **X11**: `xorg-xprop`, `xorg-xwininfo`, `xdotool`, `wmctrl`, `xorg-xset`,
  `xorg-xrandr`, `xclip`, `clipnotify`, `maim`, `slop`, `feh`,
  `xprintidle`, `gammastep`, `i3lock`, `xcolor`
- **Hyprland**: `grim`, `wl-clipboard`, `wtype`, `awww`, `hyprsunset`,
  `hyprpicker`
- **Features**: `imagemagick`, `brightnessctl`, `ddcutil` (external
  monitors), `networkmanager`, `nm-connection-editor`, `libpulse`,
  `wireplumber`, `pavucontrol`, `easyeffects`, `bluez`, `bluez-utils`,
  `blueman`, `snixembed` (legacy tray icons), `playerctl`, `libnotify`,
  `dbus`, `xdg-utils`, `xdg-user-dirs`, `pacman-contrib`, `jq`, `tmux`,
  `gpu-screen-recorder`, `tesseract` with `tesseract-data-eng`, `zbar`,
  `matugen`
- **Optional**: `power-profiles-daemon` (power profile switcher; conflicts
  with `tlp`) and more `tesseract-data-*` languages for OCR
  (`tesseract-data-spa` is enabled by default in Settings > OCR)

`i3lock-color` (shipped by Berserk Arch, also in chaotic-aur) provides
`i3lock` and gives the themed lock screen on i3.

Screen recording encodes on the GPU through VA-API, which needs your GPU's
driver (`intel-media-driver` for recent Intel, `libva-mesa-driver` for AMD).
Without one it falls back to CPU encoding, which works but costs more CPU.

## Development

Read `AGENTS.md` first: it has the project's rules and a map of the code.
`docs/berserkarch.md` covers how Berserker fits into Berserk Arch.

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
once and passes commands to it through Quickshell's IPC.

## Packaging

Berserker is published as `berserker`, `berserker-x11` and
`berserker-wayland` (one split PKGBUILD, `packaging/arch/PKGBUILD`; the
last two only carry dependencies) in Berserk Arch's `berserkarch-core`
repo. `make pkg` builds all three from the working tree into `dist/`; `make pkg-sign` does the same and signs
it with the GPG key set in `makepkg.conf`. The PKGBUILD builds from that
local tree, never from a download. A release with code changes raises the
version (`version` and `pkgver`, with `pkgrel` back to 1); a packaging-only
change raises `pkgrel`. Without either, `pacman -Syu` won't offer it.
`make install` (with `DESTDIR` and `PREFIX`) installs `/usr/bin/berserker`
and the shell in `/usr/share/berserker`.

## Logo

The dragon logo in `assets/berserker/` is the BerserkArch logo, from the
`berserk-wallpapers` package (GPL-3.0,
https://gitlab.com/berserkarch/berserk-packages/berserk-core-src/berserk-wallpapers).

## License

AGPL-3.0-or-later; see `LICENSE`. Copyright (C) 2026 the Berserk Arch
contributors. Credits for the original code and bundled assets are in
`CREDITS.md`.
