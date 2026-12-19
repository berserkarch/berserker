# TODO

What's still open after the first live Hyprland run (2026-12-19, Berserker
0.2.1). The rows refer to the checklist in `docs/hyprland-testing.md`.

## Hyprland: checklist rows not yet checked

- [ ] **Idle**: lock and screen-off after the configured times; caffeine
  and media playback prevent them (`IdleMonitor.qml`, `IdleService.qml`).
  The Quickshell `IdleMonitor` rewrite has never run in a real session,
  on i3 either. Caffeine is saved as on in this machine's `states.json`,
  so turn it off first.
- [ ] **Screen off**: `berserker screen off` / `on`.
- [ ] **Lock with a typed password**: lock and unlock work over IPC; check
  a real unlock with the password, `SUPER+L` (once it has a key), idle
  lock and lock before suspend.
- [ ] **Tray**: icons show; check that their menus open on click.
- [ ] **Overview drag**: dragging a floating window moves it to that spot
  (`HyprlandWm.pixelMove`, which assumes `hl.dsp.window.move({ x, y })`
  takes global coordinates).
- [ ] **Multi-monitor and HiDPI**: each bar shows its monitor's workspace;
  sizes and screenshot crops are right on a scaled monitor. Only one
  1080p monitor at scale 1 has been tested.
- [ ] **Per-monitor wallpaper with two monitors**, and
  `berserker wallpaper <file> -monitor <name>`.
- [ ] **Window recording** through the portal picker, and stopping a
  recording from the bar or the shortcut.
- [ ] **Colour picker** (`hyprpicker`) and **Mirror** (webcam): both need
  real clicks.
- [ ] **Log out** from the power menu exits Hyprland.
- [ ] **Bar popups opened by clicking**: they render when opened over IPC;
  check them by hand.
- [ ] **Super tap**: the release bind on `SUPER + Super_L` fires only on a
  clean tap, like `--release` on i3.
- [ ] **Focus history timing** (`focusHistoryID`) for the dock and the
  Alt-Tab order.
- [ ] **Wallpaper after login**: check that a re-login keeps the wallpaper
  picked in Berserker (see the edition item below).

## Hyprland: keys

- [ ] Clipboard (`SUPER+V`), lock (`SUPER+L`), overview (`SUPER+Tab`) and
  tools (`SUPER+S`) have no key on the edition, because it already binds
  them and `ShellKeybinds` leaves bound keys alone. Pick other default
  keys, or have the edition free them (see below).

## Berserk Arch edition (propose in `docs/berserkarch.md`, don't edit the edition)

- [ ] Drop the `SUPER+V` `cliphist` picker along with the cliphist
  watchers.
- [ ] Drop the `awww img` of the default wallpaper in `init.lua`, or run it
  only when Berserker has no saved wallpaper; it races with Berserker's
  restore at login.
- [ ] Decide which edition keys to give to Berserker (lock, overview,
  tools).
- [ ] GPU video drivers (`intel-media-driver`, `libva-mesa-driver`) in the
  edition, for hardware-encoded screen recording.

## Packaging and upstream

- [ ] Arch's `quickshell` 0.3.2-1 was built against Qt 6.12.0, and the
  system has 6.12.1. `qs kill` sometimes aborts in Wayland teardown, and
  the crash handler starts the shell again. Fix it by rebuilding
  Quickshell (from source or `quickshell-git` in chaotic-aur); don't work
  around it in Berserker.

## Undecided

- [ ] Desktop icons (`modules/desktop/`, not loaded in either session):
  keep them or remove them.

## Later

- [ ] Make Hyprland more eye candy than i3 (blur, animations), through the
  Hyprland config and QML only.
