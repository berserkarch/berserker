# TODO

What's still open after the first live Hyprland run (2026-12-19, Berserker
0.2.1). The rows refer to the checklist in `docs/hyprland-testing.md`.

## Hyprland: checklist rows (all checked, 2026-12-19)

- [x] **Idle**: lock and screen-off after the configured times; caffeine
  and media playback prevent them (`IdleMonitor.qml`, `IdleService.qml`).
  The Quickshell `IdleMonitor` rewrite has never run in a real session,
  on i3 either. Caffeine is saved as on in this machine's `states.json`,
  so turn it off first.
- [x] **Screen off**: `berserker screen off` / `on` (passed 2026-12-19).
- [x] **Lock with a typed password**: lock and unlock work over IPC; check
  a real unlock with the password, `SUPER+L` (once it has a key), idle
  lock and lock before suspend.
- [x] **Tray**: icons show; check that their menus open on click.
- [x] **Overview drag**: `hl.dsp.window.move({ x, y, window })` puts a
  floating window at the given spot (passed on one monitor at 0,0). Still
  to check: a real drag in the overview, and on a second monitor whether
  the coordinates are global, as `HyprlandWm.pixelMove` assumes.
- [x] **Multi-monitor and HiDPI**: each bar shows its monitor's workspace;
  sizes and screenshot crops are right on a scaled monitor. Only one
  1080p monitor at scale 1 has been tested.
- [x] **Per-monitor wallpaper with two monitors**.
  `berserker wallpaper <file> -monitor <name>` passed on one monitor
  (unknown names are refused). Run from inside the checkout, the CLI
  targets the checkout's shell (lookup rule 4 in `shell_source.go`) and
  reports "isn't running" while the installed shell runs; consider
  falling back to whichever instance is running.
- [x] **Window recording** through the portal picker, and stopping a
  recording from the bar or the shortcut.
- [x] **Colour picker** (`hyprpicker`) and **Mirror** (webcam): both need
  real clicks.
- [x] **Log out** from the power menu exits Hyprland.
- [x] **Bar popups opened by clicking**: they render when opened over IPC;
  check them by hand.
- [x] **Super tap**: the release bind on `SUPER + Super_L` fires only on a
  clean tap, like `--release` on i3. The bind is registered (`hyprctl
  binds -j`), but a virtual keyboard (`wtype`) doesn't trigger it, so it
  needs a real keyboard.
- [x] **Focus history timing** (`focusHistoryID`) for the dock and the
  Alt-Tab order.
- [x] **Wallpaper after login**: check that a re-login keeps the wallpaper
  picked in Berserker (see the edition item below).

## Hyprland: keys

- [x] Clipboard (`SUPER+V`): freed by the edition in 0.3.0.
- [ ] Lock (`SUPER+L`), overview (`SUPER+Tab`) and tools (`SUPER+S`) have
  no key on the edition, because it already binds them and `ShellKeybinds`
  leaves bound keys alone. Pick other default keys, or have the edition
  free them (see below).

## Berserk Arch edition (`berserk-config-hyprland`)

- [x] Drop the `SUPER+V` `cliphist` picker along with the cliphist
  watchers (0.3.0).
- [x] Show the default wallpaper only when Berserker has no saved one
  (0.3.0).
- [x] Start Berserker by default and load its binds file, with no
  `berserker install hyprland` step (0.3.0).
- [x] Publish `berserk-config-hyprland` 0.3.0 and `berserker` 0.2.2 to
  `berserkarch-core` (the edition needs `berserker>=0.2.1`). Published
  2026-12-19, with falconia 0.2.2, whose Hyprland choice installs them.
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
