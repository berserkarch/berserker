# Changelog

All notable changes to Berserker are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [0.1.0] - Unreleased

The first Berserker release: the desktop shell of
[Berserk Arch](https://berserkarch.org), with its i3 (X11) edition as a
first-class target.

### Added

- **X11/i3 support.** The shell runs as plain Quickshell on X11 with no
  daemon, using standard tools:
  - Windows and workspaces from EWMH and i3 (`xprop`, `xdotool`, `i3-msg`).
  - Wallpapers set with `feh`; the picker reads `/usr/share/backgrounds`.
  - Clipboard history with `xclip` and `clipnotify`.
  - Screenshots with `maim` and `slop`.
  - A built-in notification server.
- **Taskbar in the bar.** The middle of the bar shows the windows on the
  current workspace, per monitor, with running indicators. Settings →
  Berserker → Dock can show every window instead.
- **Overview window previews on X11.** One screen grab taken when the overview
  opens gives every visible window a preview. Windows on other workspaces keep
  the image from the last time they were on screen.
- **Shortcuts on i3.** Settings → Binds writes the shell's shortcuts to
  `~/.config/berserker/i3-binds.conf` and reloads i3:
  - Keys your i3 config already uses are marked in the panel.
  - Binds with no X11 equivalent are hidden.
  - The launcher opens on a tap of Super.
  - Default shell keys include Super+Shift+V (clipboard), Super+Shift+S
    (screenshot) and Super+BackSpace (power menu).
- **Lock screen.** Uses `i3lock-color`, laid out like Berserk Arch's i3 lock
  and coloured from the current theme. Plain `i3lock` gets a solid-colour lock.
- **Idle and sleep handling on X11.** The shell takes care of:
  - Idle dim, lock, screen off and suspend.
  - Locking before suspend.
  - `loginctl lock-session`.
  - xss-lock is no longer needed.
- **New bar indicators:** network, CPU/RAM/storage and pending package updates
  (`checkupdates`, plus AUR updates when `yay` or `paru` is installed).
- **The `berserker` command on X11:**
  - `berserker` starts the shell.
  - `berserker run`, `toggle`, `lock`, `reload`, `quit` and `screen` control
    it through `qs ipc`.
- **Arch packaging:**
  - `packaging/arch/PKGBUILD` depends only on official Arch packages.
  - `make install` (with `DESTDIR`/`PREFIX`), `make dist`, `make pkg`, and `make pkg-sign`, which also signs the package.
  - The shell installs to `/usr/share/berserker`.
- **Bundled Phosphor icon font**, so icons need no font package.
- An i3 snippet, `assets/i3/berserker.conf`, to include from your i3 config.

### Changed

- New name and identity: Berserker, with the Berserk Arch logo. About opens
  berserkarch.org. The Wayland compositor tool is now `berserkerctl`, with its
  socket at `$XDG_RUNTIME_DIR/berserkerctl.sock` and its config at
  `~/.local/share/berserker/berserkerctl.toml`.
- Licensed AGPL-3.0-or-later, matching the licence notice of the original
  code; `CREDITS.md` records where the code and bundled assets come from.
- The bar sits at the bottom by default, with a solid background.
- Rounded screen corners are off by default.
- The launcher button's Berserk Arch logo is bigger (24px).
- New tray icons start in the overflow menu; pin the ones you want on the bar.
- The Firefox media player is on by default.
- Brightness uses `brightnessctl` when there's a backlight, on X11 as well.
- On X11, Settings hides the Compositor section.
- Leftover idle commands from older configs are translated to X11 tools.

### Removed

- The AI assistant: sidebar, AI providers, AI settings and the API key store.
- The mods system: Settings panel, CLI commands and backend.
- The update checker and the `update`, `refresh`, `goodbye` and `chatlist`
  commands. Updates come through pacman.
- Nix packaging and the install script.
- All presets except Berserker Default and Liquid Glass.
- The bundled example wallpapers. The wallpaper picker falls back to Berserk
  Arch's wallpapers.

### Fixed

- Wi-Fi toggle: turning Wi-Fi off now updates the panel, and it can be turned
  back on.
- The network name no longer shows `lo` on newer NetworkManager versions.
- The brightness keys no longer fail on X11.
- Settings search opened the wrong section for entries from AI onwards.
- Helper processes no longer keep running after the shell stops.
- Fully tinted icons, such as the launcher logo, take the theme colour
  instead of staying white.
- On a new user's first start, the shell's i3 shortcuts are written and
  loaded right away instead of only after a later reload.
