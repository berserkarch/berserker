# Berserk Arch: the distro Berserker ships with

Berserker is being built as the desktop shell of **Berserk Arch** (`berserkarch`),
the author's own Arch-based distro. Decisions about defaults, dependencies,
packaging and supported desktops should start from what the distro ships.

Facts below come from an installed Berserk Arch system (checked 2026-12-17,
updated 2026-12-18 for the new i3 edition and the dropping of Openbox and
Calamares) unless marked otherwise. Press coverage is older and partly out of date; where
it disagrees with the installed system, the system wins.

## Identity

- `/etc/os-release`: `NAME="Berserk Arch"`, `ID=berserkarch`, `ID_LIKE=arch`,
  `BUILD_ID=rolling`, logo `berserkarch-logo`.
- Website: https://berserkarch.org (os-release `HOME_URL`). Wiki:
  https://berserkarch.org/wiki (it was wiki.berserkarch.org, which no longer resolves). Support/issues/privacy pages are under
  berserkarch.org. Older articles cite `berserkarch.xyz`, which is outdated.
- Source: https://github.com/berserkarch and https://gitlab.com/berserkarch.
  The author's site is https://thehackersbrain.dev (GitHub `thehackersbrain`).
  Community: r/BerserkArch.
- Positioning: security-focused, rolling release, aimed at hackers, developers
  and power users. The official site warns it is not beginner-friendly.
- Releases are dated ISOs, for example 2026.03.01 (Notebookcheck, Mar 2026).
  ISOs are on SourceForge (`sourceforge.net/projects/berserkarch`).

## Package repositories

Arch's own are in `/etc/pacman.conf`; ours, BlackArch and Chaotic-AUR are in
`/etc/pacman.d/berserkarch.conf` (from `berserk-mirrorlist` 0.3.0+), which it includes.

| Repo | Source | Contents |
|------|--------|----------|
| `core`, `extra`, `multilib` | Arch mirrors | Arch itself |
| `berserkarch-core` | `/etc/pacman.d/berserk-mirrorlist` | Distro packages: `berserk`, `berserker`, `falconia` (the installer), configs, themes, keyring |
| `berserkarch-extra` | same mirrorlist | Optional extras: tool bundles, conky, GTK theme, lazyvim |
| `berserkarch-aur` | same mirrorlist | Rebuilt AUR packages (currently only `caido-desktop`) |
| `berserkarch-kernel` | `https://kernels.berserkarch.org/$arch/` | `berserk-kernel`, `berserk-kernel-headers` |
| `blackarch` | blackarch.org | Security tools (~5000 packages) |
| `chaotic-aur` | chaotic mirrorlist | Prebuilt AUR packages (e.g. `quickshell-git`) |

The Berserk mirrorlist (`berserk-mirrorlist` 0.2.0+) lists the Cloudflare R2
mirror first, `https://packages.berserkarch.org/$repo/$arch`, then raw files
from git: `https://gitlab.com/berserkarch/berserk-packages/$repo/-/raw/main/$arch`
and `https://raw.github.com/berserkarch/$repo/main/$arch`. Packages are signed with
`berserk-keyring`. Berserker is published in `berserkarch-core` (built and
signed locally with `make pkg-sign`).

## Desktop editions

Each desktop is a `berserk-config-*` package in `berserkarch-core`: `i3wm`,
`xfce`, `kde`, `dwm`, `hyprland` (plus `gnome` in `berserkarch-extra`).
Hyprland became officially supported in May 2026. Openbox, which older press
coverage calls the default, was dropped on 2026-12-18: its package is gone
from the repos and falconia no longer offers it.

The author's own position (blog, May 2026): Hyprland is a weak fit for security
work, because many tools (Java GUIs, `xclip`, `xdotool`) need X11. That is why
Berserker has to work well on **X11/i3**, not only on Wayland.

### The i3 edition (`berserk-config-i3wm`)

Its source is the `berserk-config-i3wm` folder of the `berserk-core-src`
repo (https://gitlab.com/berserkarch/berserk-packages/berserk-core-src), with
its own `CHANGELOG.md` and `HARD-COPIES.md`. Since 0.1.0-14 it is built
around Berserker. Dependencies: `i3-wm sddm xclip xdotool qt5ct qt6ct
xdg-desktop-portal-gtk xsettingsd picom polkit-kde-agent upower berserker
i3lock-color libinput-gestures`.

Configs are shipped **globally**, so package upgrades reach every user, with a
small user file that overrides them:

| Config | Shared defaults | User file |
|--------|-----------------|-----------|
| i3 | `/usr/share/berserkarch/configs/i3/config` → `conf.d/*.conf` | `~/.config/i3/config` includes it; lines below the include win |
| picom | `/usr/share/berserkarch/configs/picom/picom.conf` | `~/.config/picom.conf` `@include`s it |
| GTK 3/4 | `/etc/xdg/gtk-{3,4}.0/settings.ini` | optional, overrides key by key |
| xsettingsd | `/etc/xdg/xsettingsd/xsettingsd.conf` | optional, replaces it completely |
| dconf | system db `local` (`/etc/dconf/db/local.d/`) | the user db |

qt5ct/qt6ct, from `berserk-config-wm-common`, can't layer and stay plain copies
in `/etc/skel` (reasons in `HARD-COPIES.md`). `/etc/skel` only reaches new
accounts. berserk 0.4.0 and newer refresh the qt5ct/qt6ct copies at login, unless
the user has edited them (`berserk refresh-configs`).

The i3 parts in `conf.d/`: `00-base`, `10-autostart` (feh, `dex` for
picom and nm-applet, xsettingsd, polkit agent, libinput-gestures),
`20-berserker` (starts `berserker`, includes its snippet, `$mod+Shift+x`
locks with `loginctl lock-session`), `30-keybinds`, `40-workspaces`,
`50-theme` (Tokyo Night), `60-rules`.

Berserker replaces the old pieces: the standalone Quickshell bar, polybar,
dunst (Berserker is the notification server), and `xss-lock` with `lock.sh`
(Berserker locks on idle, before suspend and on `loginctl lock-session`,
with the same solid, unblurred `i3lock-color` look, since blur is slow under
llvmpipe in VMs).

xsettingsd only falls back to `/etc/xdg` when `XDG_CONFIG_DIRS` is set, so
the autostart runs it as `env XDG_CONFIG_DIRS="${XDG_CONFIG_DIRS:-/etc/xdg}"
xsettingsd`. On X11, xsettingsd wins over GTK's `settings.ini`.

Other stock pieces on the i3 edition: kitty terminal, dmenu (rofi and its
`rlaunch`/`slaunch`/`claunch`/`plaunch` scripts are dwm-only since
2026-12-21; Berserker's launcher and menus replace them), feh wallpaper `/usr/share/backgrounds/berserkarch/berserkarch.png`,
NetworkManager with `nm-applet`, PipeWire with WirePlumber, `brightnessctl`,
`playerctl`, `maim`, `imagemagick`, `dex`, SDDM with
`berserk-sddm-theme`, Plymouth and GRUB themes.

The shared i3 config binds these `$mod` keys: Return, q, space, hjkl and
arrows (with Shift to move), Ctrl+h, v, f, w, e, a, r, Tab, 1–0 (with Shift),
Shift+space/f/p/c/r/e/x, plus mic mute. The shell's i3 binds file leaves any
key i3 already uses out (`modules/services/ShellKeybinds.qml` reads every
loaded i3 file through `i3-msg -t get_config`), which on this config means
the overview (Super+Tab), lock (Super+L) and settings (Super+Shift+C) keys.

### The Hyprland edition (`berserk-config-hyprland`)

Source: https://github.com/thehackersbrain/berserk-config-hyprland
is the old location; it now lives in the `berserk-config-hyprland` folder of
`berserk-core-src` (0.4.0-1, 2026-12-22). Hyprland 0.57 or newer, configured in
Lua. It depends on `berserker-wayland` and `berserk-config-wm-common` (GTK, Qt
and dconf theming), doesn't use rofi, and installs next to the other
window-manager editions.

The Hyprland config layers like the i3 one: `~/.config/hypr/hyprland.lua`
(from `/etc/skel`, the user's) does `require("berserk")`, which loads
`/usr/share/berserkarch/configs/hyprland/berserk/init.lua` (the package's).
A user with no `hyprland.lua` gets `/etc/xdg/hypr/hyprland.lua`, which loads the same
defaults; the package never writes to homes. `init.lua` loads `berserk.vm` (VM detection: software cursor, blur and
shadows off, guest agents, software GL for kitty under vmwgfx) and, at the
end, `berserk.extra`. Settings below the `require` line in the user file
win.

What it starts at login: `awww-daemon` (plus `awww img` with the default
wallpaper while Berserker has no saved one) and `berserker` (`init.lua`);
`clipsync` if present and `hyprpolkitagent` (`extra.lua`). At the end of
`init.lua` it loads `~/.config/berserker/hyprland.lua` (Berserker's binds
and look) unless the user's own `hyprland.lua` already does. Before 0.3.0 it started waybar,
dunst and two `cliphist` watchers, and shipped `hyprlock.conf`, waybar and
dunst configs.

Look (0.3.0): the Berserker Default look, so a first login looks the same
as once Berserker runs: gaps 2/4, border 2 in Tokyonight (`#87abf8`,
inactive `#272937`), rounding 16, shadow (range 8) and blur (size 4, 2
passes) on, slide animations, dwindle layout. Berserker then writes the
same look in the current theme's colours. Before 0.3.0: gaps 3, grey
borders, rounding 1.

**How Berserker fits (as of 2026-12-19).** Berserker runs standalone on
Hyprland, as on i3: plain Quickshell, no Go daemon, window and workspace
state from `Quickshell.Hyprland`, and the work done by existing tools
(`wl-paste --watch`/`wl-copy`, `grim`, `awww`, `wtype`, `brightnessctl`,
`nmcli`). Its lock is its own `WlSessionLock` screen with PAM, not
`hyprlock`, and it handles idle itself (Quickshell's `IdleMonitor`), so no
`hypridle` is needed. Berserker replaces waybar and dunst. Changes the
edition would need, for the maintainer to decide:

Done in `berserk-config-hyprland` 0.3.0 (2026-12-19): it depends on
`berserker`, starts it, drops waybar, dunst, cliphist and hyprlock and
their skel configs, frees `SUPER+V`, shows the default wallpaper only until
Berserker has a saved one, and loads Berserker's file from `init.lua`
unless the user's own `hyprland.lua` already does. The notes below are the
reasons.

- Start `berserker` instead of `waybar` (`init.lua`), and drop `dunst` and
  both `cliphist` watchers (`extra.lua`). Berserker is the notification
  server, and its clipboard history (pins, aliases) runs its own
  `wl-paste --watch`; with `cliphist` too, every copy is stored twice.
  Also drop the `SUPER+V` bind (`init.lua`, the `cliphist` rofi picker):
  seen live on 2026-12-19, Berserker leaves the key alone because the
  edition binds it, so `SUPER+V` keeps opening an empty `cliphist` list
  and Berserker's clipboard gets no key at all.
- Keep `awww-daemon`, but drop the `awww img` of the default wallpaper
  that follows it in `init.lua` (or run it only when
  `~/.local/state/berserker/wallpaper.json` doesn't exist). Berserker sets
  and restores the wallpaper picked in its Wallpapers tab through `awww`
  (and starts the daemon if it isn't running). The edition's `sleep 1 &&
  awww img ...` races with that restore at login and can put the default
  back.
- Include Berserker's generated file, best at the end of `init.lua` so
  existing users get it too:
  `pcall(dofile, (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/berserker/hyprland.lua")`.
  It holds the shell's binds (`hl.bind`, described `[Berserker] ...`) and
  the look from Settings > Compositor (`hl.config`). Berserker looks for
  this line in both `init.lua` and the user's `hyprland.lua`. With
  `pcall`, a missing or broken file never stops Hyprland's config loading.
- Once included, Berserker's look replaces the edition's. Since 0.3.0 the
  edition's own look is the Berserker Default one (gaps 2/4, rounding 16,
  Tokyonight borders), so nothing changes when Berserker takes over. The
  edition's VM fixes are kept on top (blur and shadows stay off in a VM).
- Dependencies: `berserker`; `waybar`, `dunst` and `cliphist` are no longer
  needed. `rofi` stays for the launch scripts and the cheat sheet.
- Key conflicts. Berserker leaves out any key Hyprland already binds (read
  from `hyprctl binds -j`), which on this config means clipboard
  (`SUPER+V`, the `cliphist` picker), lock (`SUPER+L`,
  focus right), overview (`SUPER+Tab`, previous workspace), tools
  (`SUPER+S`, scratchpad), screenshot (`SUPER+Shift+S`, move to scratchpad)
  and the media, volume and brightness keys (bound to `wpctl`,
  `brightnessctl` and `playerctl` directly). Confirmed on a live session:
  the conflict check works, but it leaves clipboard, lock, overview and
  tools with no key. The edition should free some of these keys or give
  them to Berserker (open item in `TODO.md`).

### The XFCE edition (`berserk-config-xfce`)

Since 0.6.0-1 (2026-12-21) the edition runs Berserker: it depends on
`berserker>=0.2.3`, autostarts it for every XFCE login
(`/etc/xdg/autostart/berserker.desktop`) and drops polybar, xfce4-panel,
LightDM's greeter config and picom. Its xfconf defaults live in
`/etc/xdg/xdg-berserkarch` (first in `XDG_CONFIG_DIRS` in XFCE sessions,
via `/etc/profile.d/berserkarch-xfce.sh`), not in skel, so updates reach
installed systems. Details in `docs/xfce-edition.md`, the test checklist is
`docs/xfce-testing.md`.

## The `berserk` package manager

`berserk` (in `berserkarch-core`, source `github.com/thehackersbrain/berserk`)
is Berserk Arch's default package manager. It works on top of pacman: a curated
catalog of security tools, then pacman's repos, then the AUR.
It installs tools from their original sources through Go, Cargo, pip/pipx, npm,
gem, pacman, GitHub releases and Docker. The catalog, with profiles, tools and
containers as YAML, lives in `github.com/berserkarch/berserk-repo`.

Commands: `doctor fix install list remove run search self-update sync update`. For
example `berserk install --profile ad-attacks` or `berserk run kali-cli`.

Berserker never uses the bare name `berserk`, and should keep it that way: it
belongs to this tool. (`berserker update` was removed in part for this reason.)

## Implications for Berserker

- **X11/i3 is a first-class target.** Anything Wayland-only (`ScreencopyView`,
  `ToplevelManager`, layer-shell, the Hyprland look file) needs an X11 path or
  must be hidden on X11.
- **Hyprland is the only Wayland target**, run standalone like i3
  (`Platform.standalone`). Niri and Mango are out of scope. Hyprland-only
  tools (`grim`, `wl-clipboard`, `wtype`, `awww`) are in `extra` and in the
  package's dependencies.
- **Use what the distro already ships:** `i3lock-color`, `brightnessctl`, `maim`,
  `imagemagick`, `xdotool`, `nmcli`, `playerctl`, `feh`, `xprintidle`. The
  package depends on these rather than pulling in new ones.
- **No AUR dependencies.** The maintainer won't build or maintain AUR
  packages. Dependencies come from Arch's `core`/`extra` (or, failing that,
  `chaotic-aur`, which is enabled); anything packaged nowhere else is
  bundled in the repo, like the Phosphor icon font in `assets/fonts/phosphor`.
  `packages.txt` lists the dependencies.
- **Packaging:** shipped as `berserker` in `berserkarch-core`, split by
  session since 0.2.3-2: `berserker-x11` (i3, XFCE) and `berserker-wayland`
  (Hyprland) carry only their session's tools, and each edition depends on
  its half; users get
  updates through `pacman -Syu` when `pkgrel`/`pkgver` goes up. Package
  upgrades never touch `~/.config/berserker`; the shell itself applies a
  changed shipped preset at its next start, for users who are on it and
  changed nothing. Users with their own preset keep it.
- **Branding and links:** About → https://berserkarch.org, Donate →
  https://thehackersbrain.dev. There is no update channel for the shell beyond
  pacman.
- **VMs are common** (QEMU/KVM, VMware, VirtualBox are explicitly targeted).
  Avoid effects that are expensive under software rendering; the lock screen
  has no blur for this reason.

## Installer and live ISO

- The installer is **falconia** (`github.com/berserkarch/falconia`), a TUI
  that installs one desktop edition chosen during the install, or none.
  Calamares, which older coverage describes, was retired on 2026-12-18.
- The live ISO has no desktop: it boots to a console (`multi-user.target`)
  and the motd points to `falconia`. So Berserker first runs on the installed
  system, never in the live session.
- For the i3 edition, falconia installs `berserk-config-i3wm` (and with it
  Berserker) and enables `bluetooth.service`, so the Bluetooth panel works
  out of the box.
- For the Hyprland edition, falconia (0.2.2 and newer, 2026-12-19) installs
  `berserk-config-hyprland` (and with it Berserker), without waybar, dunst
  or cliphist. `bluetooth.service` is enabled there too.

## Sources

- The installed system: `/etc/os-release`, `/etc/pacman.conf`, `pacman -Sl`,
  `pacman -Qi/-Ql berserk-config-i3wm`, `~/.config/i3/`, and the
  `berserk-config-i3wm` source.
- The `berserk-config-hyprland` source
  (https://github.com/thehackersbrain/berserk-config-hyprland, 0.3.0-1).
- https://official-web-self-mu.vercel.app/ (official site deployment) and its blog post
  https://official-web-self-mu.vercel.app/blog/berserkarch-hyprland-and-berserk-support
- https://www.linuxlinks.com/beserk-arch-bleeding-edge-security-centric-arch-based-linux-distribution/
- https://www.notebookcheck.net/Berserk-Arch-2026-03-01-drops-with-Mesa-26-0-1-Vim-9-2-and-more.1240263.0.html
- https://gitlab.com/berserkarch, https://sourceforge.net/projects/berserkarch
