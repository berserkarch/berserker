# Berserk Arch: the distro Berserker ships with

Berserker is being built as the desktop shell of **Berserk Arch** (`berserkarch`),
the author's own Arch-based distro. Decisions about defaults, dependencies,
packaging and supported desktops should start from what the distro ships.

Facts below come from an installed Berserk Arch system (checked 2026-12-17)
unless marked otherwise. Press coverage is older and partly out of date; where
it disagrees with the installed system, the system wins.

## Identity

- `/etc/os-release`: `NAME="Berserk Arch"`, `ID=berserkarch`, `ID_LIKE=arch`,
  `BUILD_ID=rolling`, logo `berserkarch-logo`.
- Website: https://berserkarch.org (os-release `HOME_URL`). Wiki:
  https://wiki.berserkarch.org. Support/issues/privacy pages are under
  berserkarch.org. Older articles cite `berserkarch.xyz`, which is outdated.
- Source: https://github.com/berserkarch and https://gitlab.com/berserkarch.
  The author's site is https://thehackersbrain.dev (GitHub `thehackersbrain`).
  Community: r/BerserkArch.
- Positioning: security-focused, rolling release, aimed at hackers, developers
  and power users. The official site warns it is not beginner-friendly.
- Releases are dated ISOs, for example 2026.03.01 (Notebookcheck, Mar 2026).
  ISOs are on SourceForge (`sourceforge.net/projects/berserkarch`).

## Package repositories (`/etc/pacman.conf`)

| Repo | Source | Contents |
|------|--------|----------|
| `core`, `extra`, `multilib` | Arch mirrors | Arch itself |
| `berserkarch-core` | `/etc/pacman.d/berserk-mirrorlist` | Distro packages: `berserk`, configs, themes, Calamares, keyring |
| `berserkarch-extra` | same mirrorlist | Optional extras: tool bundles, polybar, conky, GTK theme, lazyvim |
| `berserkarch-kernel` | `https://kernels.berserkarch.org/$arch/` | `berserk-kernel`, `berserk-kernel-headers` |
| `blackarch` | blackarch.org | Security tools (~5000 packages) |
| `chaotic-aur` | chaotic mirrorlist | Prebuilt AUR packages (e.g. `quickshell-git`) |

The Berserk mirrorlist serves raw files from git:
`https://gitlab.com/berserkarch/berserk-packages/$repo/-/raw/main/$arch` and
`https://raw.github.com/berserkarch/$repo/main/$arch`. Packages are signed with
`berserk-keyring`. A Berserker package would go in `berserkarch-core`.

## Desktop editions

Each desktop is a `berserk-config-*` package in `berserkarch-core`: `i3wm`,
`openbox`, `xfce`, `kde`, `dwm`, `hyprland` (plus `gnome` in `berserkarch-extra`).
Press coverage calls Openbox the default. Hyprland became officially supported
in May 2026.

The author's own position (blog, May 2026): Hyprland is a weak fit for security
work, because many tools (Java GUIs, `xclip`, `xdotool`) need X11. That is why
Berserker has to work well on **X11/i3**, not only on Wayland.

### The i3 edition (`berserk-config-i3wm` 0.1.0)

This is what Berserker replaces on i3. Dependencies: `i3-wm sddm xclip xdotool
qt5ct qt6ct xdg-desktop-portal-gtk dunst xsettingsd picom polkit-kde-agent
upower quickshell i3lock-color`.

It installs into `/etc/skel/.config`:
- `i3/config` and `i3/lock.sh`. The lock is a themed `i3lock-color` run by
  `xss-lock`. It uses a solid background with **no blur**, on purpose: blur is
  slow under llvmpipe (software rendering in VMs).
- `quickshell/`: a small standalone bar (Tokyo Night palette) with no Berserker
  code. The i3 config starts it with a bare `qs`.
- `polybar/` (Catppuccin flavours), `dunst/dunstrc`, `picom.conf`,
  GTK/Qt/nwg-look settings, and a dconf profile.

The package's `URL` field points at `thehackersbrain/berserk-config-hyprland`.
That looks like a copy-paste slip in the PKGBUILD.

Other stock pieces on the i3 edition: kitty terminal, rofi/dmenu (launch
scripts in `/usr/share/berserkarch/scripts`: `rlaunch`, `slaunch`, `claunch`,
`plaunch`), feh wallpaper `/usr/share/backgrounds/berserkarch/berserkarch.png`,
NetworkManager with `nm-applet`, PipeWire with WirePlumber, `brightnessctl`,
`playerctl`, `maim`, `imagemagick`, `dex`, `libinput-gestures`, SDDM with
`berserk-sddm-theme`, Plymouth and GRUB themes.

The stock i3 config already binds most `$mod` keys: hjkl and arrows,
1–0, Tab, a, f, v, q, d, space, Shift+c/r/e/x, plus the volume keys. The
shell's i3 binds file leaves those keys out (see `modules/services/X11Keybinds.qml`).

## The `berserk` tool manager

`berserk` (in `berserkarch-core`, source `github.com/thehackersbrain/berserk`)
is a curated offensive-security tool manager. It is not a pacman replacement.
It installs tools from their original sources through Go, Cargo, pip/pipx, npm,
gem, pacman, GitHub releases and Docker. The catalog, with profiles, tools and
containers as YAML, lives in `github.com/berserkarch/berserk-repo`.

Commands: `doctor install list remove run search self-update sync update`. For
example `berserk install --profile ad-attacks` or `berserk run kali-cli`.

Berserker never uses the bare name `berserk`, and should keep it that way: it
belongs to this tool. (`berserker update` was removed in part for this reason.)

## Implications for Berserker

- **X11/i3 is a first-class target.** Anything Wayland-only (`ScreencopyView`,
  `ToplevelManager`, layer-shell, berserkerctl compositor config) needs an X11 path or
  must be hidden on X11.
- **Use what the distro already ships:** `i3lock-color`, `brightnessctl`, `maim`,
  `imagemagick`, `xdotool`, `nmcli`, `playerctl`, `feh`, `dunst`. A Berserker
  package should depend on these rather than pull in new ones.
- **No AUR dependencies.** The maintainer won't build or maintain AUR
  packages. Dependencies come from Arch's `core`/`extra` (or, failing that,
  `chaotic-aur`, which is enabled); anything packaged nowhere else is
  bundled in the repo, like the Phosphor icon font in `assets/fonts/phosphor`.
  `packages.txt` lists the dependencies.
- **Packaging:** ship as a `berserkarch-core` package. It should take over the
  `quickshell/` and `polybar/` parts of `berserk-config-i3wm`, and start with
  `qs -p <install dir>` (or the `berserker` binary) instead of a bare `qs`.
- **Branding and links:** About → https://berserkarch.org, Donate →
  https://thehackersbrain.dev. There is no update channel for the shell beyond
  pacman.
- **VMs are common** (QEMU/KVM, VMware, VirtualBox are explicitly targeted).
  Avoid effects that are expensive under software rendering. For example, the
  lockscreen blur should be off or cheap.

## Open questions

- The **installer** is Calamares (`berserk-calamares`, `berserk-calamares-next`
  in the repo; Notebookcheck agrees), while the official site advertises a "CLI-based installer".
- Which desktop the **default ISO** boots into: Openbox per older coverage, while
  the author's machines run i3.

## Sources

- The installed system: `/etc/os-release`, `/etc/pacman.conf`, `pacman -Sl`,
  `pacman -Qi/-Ql berserk-config-i3wm`, `~/.config/i3/`.
- https://official-web-self-mu.vercel.app/ (official site deployment) and its blog post
  https://official-web-self-mu.vercel.app/blog/berserkarch-hyprland-and-berserk-support
- https://www.linuxlinks.com/beserk-arch-bleeding-edge-security-centric-arch-based-linux-distribution/
- https://www.notebookcheck.net/Berserk-Arch-2026-03-01-drops-with-Mesa-26-0-1-Vim-9-2-and-more.1240263.0.html
- https://gitlab.com/berserkarch, https://sourceforge.net/projects/berserkarch
