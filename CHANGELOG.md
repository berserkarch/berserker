# Changelog

All notable changes to Berserker are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [0.5.1] - 2026-12-26

### Removed

- **The workspace overview**, with its dock button, its settings, the Window
  Preview setting, its shortcut and `berserker run overview`. The window
  managers already cover it, and on X11 it needed screenshots of your windows.
  Old config files and presets still load. Super+Tab is free on XFCE; on i3 and
  Hyprland it still goes to the previous workspace. Clicking your name in the
  notch goes from the dashboard to the launcher.

### Changed

- X11: with many windows open, switching between them takes less work. Berserker
  reads only the two windows involved instead of all of them.
- Shadows take far less work. Without 3D and with hack mode off, Berserker now
  uses about half the CPU it did in 0.4.0. The bar, notch, dock and popups each have one light shadow. Before, the
  whole screen was blurred again on every change, and the buttons in the bar had
  shadows of their own on top. Those buttons look a little flatter now, and the
  screen frame no longer has a shadow. The shadow settings still apply.
- In hack mode, the dashboard is unloaded once it has been closed for 2 minutes.
  The next time, it takes a moment longer to open.

### Security

- X11: once you had opened the overview, every workspace switch saved a
  screenshot in `~/.cache/berserker`. That is gone with the overview, and the
  screenshots already there are deleted when the shell starts.

## [0.4.0] - 2026-12-24

### Added

- **Your changes get a preset of their own.** The first change on a shipped
  preset creates one, such as "Berserker Default (Custom)", and later changes
  are saved into it. Switching presets no longer loses your changes, and the
  shipped presets are always there to go back to.
- **Updates to a shipped preset now reach you** if you're on it and changed
  nothing. They are applied when the shell starts.

### Changed

- Every preset of yours follows your changes while it's active, including ones
  you saved earlier. The first time, if your settings differ from the active
  preset, they go into a new "(Custom)" preset instead of overwriting it.
- Creating a preset switches to it.
- Applying a preset resets the settings it doesn't mention to their defaults,
  such as the colour scheme. The wallpaper folders and scaling are kept.

### Fixed

- Preset names with quotes and other special characters work, and creating or
  renaming a preset no longer overwrites one with the same name.

## [0.3.0] - 2026-12-24

In the testing channel only; released to everyone as part of 0.4.0.

### Added

- **Hack mode**, a lighter shell for heavy work, in place of game mode. It
  turns off the shell's shadows and most of its animations, and the bar's
  gauges update every 5 seconds instead of 2. On Hyprland it also turns off
  window animations, blur, shadows and transparency.
- **Hack mode is on by default in virtual machines**, including existing
  installs after this update. To turn it off, use its button in the dashboard's
  quick controls or `berserker run hackmode`; your choice is remembered. On
  hardware it stays off until you turn it on.
- `berserker run hackmode` switches it, so it can be bound to a key.

### Changed

- Hack mode keeps window gaps, borders and rounding on Hyprland, which game mode
  removed.

### Removed

- Game mode. Its saved setting isn't carried over: hack mode starts from the
  default above.

## [0.2.4] - 2026-12-24

### Fixed

- **High CPU use while idle without 3D graphics**, as in most VMs: about 83%
  of a core on the i3 edition. The bar's CPU, RAM and storage gauges glided to
  every new reading, and each step redrew the shadow of the whole panel. They
  now jump to the new value, in whole percents.
- The launcher, preloaded in the background after login, no longer takes the
  keyboard focus while it's hidden, which kept a cursor blinking and the panel
  redrawing.

## [0.2.3-2] - 2026-12-21

Packaging only; the shell is unchanged.

### Changed

- **The package is split by session.** `berserker` keeps the shell and the
  tools every session uses; `berserker-x11` (i3, XFCE) and
  `berserker-wayland` (Hyprland) only pull in their session's tools, so an
  X11 install no longer gets grim, awww, hyprsunset and the rest, and a
  Hyprland one no longer gets maim, feh, i3lock and the rest. The Berserk
  Arch editions depend on their half. If you installed `berserker` on its
  own, install the half for your session; the other session's tools stay
  installed as orphans (`pacman -Qdt`).

## [0.2.3] - 2026-12-21

Berserker runs on XFCE and is the default shell of Berserk Arch's XFCE
edition (`berserk-config-xfce` 0.6.0), which starts it at every login in
place of xfce4-panel and polybar. Tested on XFCE 4.20 in a VM; i3 and
Hyprland were not run for this release.

### Added

- **XFCE support.** Berserker detects an XFCE session and uses XFCE's own
  tools where it has them; the generic X11 code (workspaces, windows,
  screenshots, clipboard, ...) runs as on i3:
  - the wallpaper is set through xfdesktop (`xfconf-query`), on every
    workspace of every monitor; feh's image would be hidden under
    xfdesktop's window;
  - shell shortcuts are written to XFCE's keyboard shortcuts (xfconf) and
    work at once. Keys XFCE already binds are left out and listed in
    Settings > Binds, and the brightness keys stay with
    xfce4-power-manager;
  - a tap of Super opens the launcher through `xcape`: a shortcut on Super
    alone would block xfwm4's Super shortcuts;
  - lock goes through `xflock4` (xfce4-screensaver); xfce4-power-manager
    and xfce4-screensaver handle idle, screen blanking and suspend, and
    Settings > System > Idle links to their settings;
  - caffeine uses xfce4-power-manager's presentation mode, and logout goes
    through `xfce4-session-logout`;
  - Berserker takes notifications over from xfce4-notifyd as from dunst.
- `berserker install xfce` takes xfce4-panel out of your XFCE session, and
  `berserker remove xfce` brings it back. The XFCE edition runs it at login,
  so edition users don't need to.
- `docs/xfce-testing.md`, the XFCE test checklist, and
  `docs/xfce-edition.md`, what the edition changed for Berserker.

### Fixed

On X11 window managers other than i3 (found on xfwm4):

- After a panel closed, keyboard focus stayed on the shell, so typing went
  nowhere until you clicked a window. Focus now returns to the last window
  on the current workspace.
- The bar showed 10 workspaces even when the window manager has fewer (5
  on XFCE); it now shows no more than exist.
- A bar or dock on the left or right side now reserves its space on xfwm4.

### Changed

- New dependency: `xcape` (Arch `extra`).
- `berserker install` and `remove` pick XFCE when run in an XFCE session
  without a window manager named.

## [0.2.2] - 2026-12-19

Berserker is the default shell of Berserk Arch's Hyprland edition
(`berserk-config-hyprland` 0.3.0), which starts it and loads its binds.

### Changed

- `berserker install` and `berserker remove` work out the window manager
  from the session when none is named (Hyprland, or i3 on X11).
- `berserk-config-hyprland` 0.3.0 depends on Berserker, starts it in place
  of waybar, dunst and cliphist, loads its binds file, frees `SUPER+V` and
  uses the Berserker Default look (gaps 2/4, rounding 16, theme borders)
  from the first login.
- The package's post-install note covers Hyprland: the edition needs no
  `berserker install hyprland`; your own Hyprland config does.

## [0.2.1] - 2026-12-19

The first run on a real Hyprland session (Hyprland 0.57.2), with fixes for
what it found. Most of the `docs/hyprland-testing.md` checklist now passes;
`TODO.md` lists what's left.

### Fixed

- **Hyprland: the launcher, dashboard, notch modules and overview didn't
  open.** Quickshell's per-monitor `focused` flag and its active window stay
  empty until focus first moves, so no screen counted as focused. The
  focused monitor now comes from `Hyprland.focusedMonitor`, and the focused
  window falls back to Hyprland's own focus history.
- **Hyprland: the overview showed no window previews.** Window positions and
  sizes come from Quickshell as Qt lists, not JS arrays, so every window
  counted as 0×0.
- **Hyprland: night light didn't turn on.** hyprsunset could start before
  its temperature was set and exit at once. It's now started explicitly
  with the temperature.
- Night light and caffeine are re-applied at startup again. The restore ran
  before `states.json` had loaded (on i3 too).
- After a quick restart (`qs kill` then `qs -p`, or the reload shortcut),
  notifications were dropped for the whole session: the new shell saw the
  old one still holding the notification name and gave up. It now waits up
  to 3 s for it to exit (on i3 too).
- Screen recording works without a VA-API driver: gpu-screen-recorder falls
  back to CPU encoding when the GPU can't encode.
- Recording file names use local time, like screenshots, instead of UTC.
- Two log warnings: dock buttons read a window that had just closed, and the
  lock screen's media player was missing an import.

## [0.2.0] - 2026-12-19

### Added

- **Hyprland support**, standalone like on i3: plain Quickshell, window and
  workspace state from `Quickshell.Hyprland`, and existing tools doing the
  work: `grim`, `wl-clipboard`, `wtype`, `awww`, `hyprsunset`, `hyprpicker`.
  The lock screen is Berserker's own (`WlSessionLock` with PAM); idle uses
  Quickshell's `IdleMonitor`.
- Shell shortcuts and the Settings > Compositor look on Hyprland, written to
  `~/.config/berserker/hyprland.lua`. Keys Hyprland already binds are left
  out. `berserker install hyprland` adds the include line.
- The tools menu wraps existing tools on both platforms:
  - screen recording with `gpu-screen-recorder`;
  - OCR and QR with `tesseract` and `zbarimg`;
  - a colour picker with `xcolor` (X11) or `hyprpicker`;
  - wallpaper colours with `matugen`;
  - power profiles with `powerprofilesctl`;
  - game mode;
  - link previews.
- Per-monitor wallpapers with `feh` and `awww img -o`, and
  `berserker wallpaper <file> -monitor <name>`.
- Animated GIF wallpapers on Hyprland through `awww`.
- `docs/hyprland-testing.md`, the test checklist for a real Hyprland login.

### Changed

- `berserker` is now only a launcher plus a CLI that reaches the running
  shell through `qs ipc`. Its IPC targets are `berserker`, `lockscreen`,
  `brightness`, `wallpaper`, `preset`, `notifications`, `suspend` and
  `pomodoro`.
- The wallpaper is set by `feh` or `awww`; the shell no longer draws it.
- Versioning: a release with code changes raises the version; a
  packaging-only change raises `pkgrel`.

### Removed

- The Go daemon, `berserkerctl`, and everything only they used. The Go code
  went from about 24,700 to 2,000 lines.
- Video wallpapers, and the wallpaper tint and OLED options: neither tool
  supports them.

### Fixed

- The i3 lock screen background never showed the wallpaper.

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
