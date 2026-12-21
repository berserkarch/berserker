# Testing Berserker on XFCE

Checklist for the XFCE session (X11, xfwm4), like `docs/hyprland-testing.md`.
Berserker detects XFCE with `Platform.isXfce` (X11 and `XDG_CURRENT_DESKTOP`
contains `XFCE`); the Go CLI with `isXfceSession()`. Edition changes found
while testing go to `docs/xfce-edition.md`.

The XFCE session sets `XDG_CONFIG_HOME`, `XDG_CACHE_HOME` and
`XDG_DATA_HOME` to the real home, so a scratch `HOME` alone doesn't isolate a
test run: it still uses `~/.config/berserker`. Quickshell reloads changed
QML files in a running shell, so edits take effect at once.

## Checked live (2026-12-21, VM, XFCE 4.20, checkout run with `qs -p .`)

- [x] Bar at the bottom: xfwm4 takes its strut (work area 1920x1032).
- [x] Bar on the left: xfwm4 takes the side strut (work area from x=48).
- [x] Workspaces: 5 dots for xfwm4's 5 desktops (was 10), switching works.
- [x] Launcher, overview (live previews), dashboard, notes open.
- [x] Focus goes back to the previous window after a panel closes, also on
      an empty desktop (no desktop switch).
- [x] Notifications: Berserker takes `org.freedesktop.Notifications` over
      (from dunst here); popups show in the notch.
- [x] Wallpaper: xfdesktop shows the image set from Berserker.
- [x] Lock: runs `xflock4` (tested with a stand-in, so the VM wasn't locked).
- [x] Caffeine: sets and clears xfce4-power-manager's presentation mode,
      which inhibits xfce4-screensaver and turns DPMS off.
- [x] Keybinds: written to `xfce4-keyboard-shortcuts`, fire at once
      (Super+N opens notes); keys XFCE binds are skipped; removed entries
      are only ever Berserker's.
- [x] Settings > System > Idle: XFCE note and buttons that open
      xfce4-power-manager-settings / xfce4-screensaver-preferences.

## Still to test

- [ ] Real lock and unlock through xfce4-screensaver (`berserker lock`,
      `loginctl lock-session`, the power menu, Super+L).
- [ ] Logout from the power menu (`xfce4-session-logout --logout`).
- [ ] Suspend and wake: xfce4-screensaver locks; Berserker comes back cleanly.
- [ ] With `berserker` 0.2.3 and `berserk-config-xfce` 0.6.0 installed,
      log out and in: Berserker starts on its own, no xfce4-panel, no
      polybar, no xfce4-notifyd. Also with a fresh user (skel).
- [ ] Tap of Super with a real keyboard (xcape), and Super+1..9 after it.
- [ ] Two monitors: wallpaper per monitor, workspaces, bar on each screen.
- [ ] i3 and Hyprland sessions after these changes (not run on 2026-12-21).
