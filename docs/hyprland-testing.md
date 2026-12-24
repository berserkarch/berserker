# Testing Berserker on Hyprland

Berserker's Hyprland support (standalone, like i3: see `AGENTS.md`) was
written and checked without a Hyprland session: QML lint, Go tests, the
scripts run against stand-in tools, and the whole shell loaded on X11. This
checklist covers what only a real Hyprland login can show.

Hyprland needs a GPU device: in a VM, give it a 3D-capable virtual GPU
(virtio-gpu with 3D/virgl, or VMware's SVGA with 3D on). It can't run nested
inside an X11 session without DRI3. Screen recording needs a real GPU and
won't work in most VMs.

## Setting up a test session

### On a fresh Hyprland-edition install (recommended)

1. Build Berserker from this repository (`make pkg`) and install it on the
   test machine: `sudo pacman -U berserker-*.pkg.tar.zst`. It pulls in the
   Hyprland tools it wraps (`grim`, `wl-clipboard`, `wtype`, `awww`,
   `hyprsunset`, `hyprpicker`, ...).
2. With `berserk-config-hyprland` 0.3.0 or newer there's nothing to change:
   the edition starts Berserker in place of waybar, dunst and cliphist and
   loads Berserker's file from its shared `init.lua`. With an older
   edition, edit `/usr/share/berserkarch/configs/hyprland/berserk/` with
   sudo: `waybar` becomes `berserker` in `init.lua`, and the `dunst` and
   `cliphist` lines go from `extra.lua`.
3. Only with an older edition or your own config: run
   `berserker install` (it detects Hyprland): it adds Berserker's include line at
   the end of `~/.config/hypr/hyprland.lua` (`berserker remove hyprland`
   takes it out). By hand, the line is:

   ```lua
   pcall(dofile, (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/berserker/hyprland.lua")
   ```

4. Log out and back in (or `hyprctl reload` and start `berserker` from a
   terminal).

### On an i3 install

`berserk-config-hyprland` conflicts with `berserk-config-i3wm`, so point
Hyprland at the edition's files from a clone instead of installing the
package: install `hyprland` and the Berserker package as above, make
`~/.config/hypr/hyprland.lua` from the clone's
`config/user/hypr/hyprland.lua` with its two
`/usr/share/berserkarch/configs/hyprland/` paths pointing at the clone's
`config/share/hyprland/`, make the step 2 edits in the clone, then steps 3
and 4.

If the edition's files were copied into `~/.config/hypr/lib/berserk/`
instead (the `require("berserk")` layout), make the step 2 edits there; no
sudo is needed.

### Reading the log

Start the shell from a terminal inside Hyprland to see its log:
`qs kill -p /usr/share/berserker; qs -p /usr/share/berserker` (or `qs -p .`
in a checkout). With Arch's `quickshell` built against an
older Qt than the one installed, `qs kill` sometimes crashes Quickshell,
and its crash handler starts the shell again; check `qs list --all` and
stop leftovers with `kill -9`. `qs log -p /usr/share/berserker` shows a running shell's
log. For a report, the log plus `hyprctl version` and the failing row of
the checklist below is enough.

## Checklist

| Feature | Check | If it fails, look at |
|---------|-------|----------------------|
| Startup | One bar, dock and notch; no errors in the log (`qs log -p /usr/share/berserker`) | `Platform.isHyprland`, `backend/cmd/berserker/standalone.go` |
| Workspaces | Bar shows Hyprland's workspaces, the active one highlighted; clicking switches; scrolling the bar moves relative | `HyprlandWm.qml` (`snapshot`, `dispatch`) |
| Windows | Dock shows open apps and the focused one; overview lists windows per workspace with previews; closing and moving from the overview works | `HyprlandWm.qml`, `TaskbarApps.qml`, `WindowToplevel.qml` |
| Overview drag | Dragging a floating window in the overview moves it to that spot | `HyprlandWm.pixelMove`: assumes `hl.dsp.window.move({ x, y })` takes global coordinates |
| Multi-monitor | Each bar shows its own monitor's workspace; HiDPI sizes look right | `HyprlandWm.monitorState` (logical size from scale and transform) |
| Notifications | `notify-send test` pops up in Berserker; no dunst running | `LocalNotifications.qml` |
| Tray | Tray icons show and their menus open | `BerserkerctlSystemTray.qml` (Quickshell `SystemTray`) |
| Launcher | Apps listed with icons and launch | `BerserkerctlBackend.qml` (`DesktopEntries`) |
| Clipboard | Copying text and an image adds entries; pinning, renaming and pasting back work | `LocalClipboard.qml` (`wl-paste --watch`, `wl-copy`) |
| Emoji | Picking an emoji types it into the focused window | `LocalClipboard.qml` (`wtype`) |
| Screenshots | Region (on the frozen frame), window and full-screen shots; correct size on a scaled monitor; copied to the clipboard | `LocalScreenshot.qml` (`grim`, crop scaling), `Screenshot.qml` |
| Wallpaper | Picking one in the Wallpapers tab sets it; Fill/Center/Scale work; it comes back after a restart | `LocalWallpaper.qml` (`awww`) |
| Per-monitor wallpaper | With two monitors, the "this monitor" toggle gives the focused one its own wallpaper; turning it off brings back the shared one; `berserker wallpaper <file> -monitor <name>` works too | `LocalWallpaper.qml` (`awww img -o`) |
| GIF wallpaper | GIFs in the wallpaper folder are listed (GIF filter); picking one animates it; the lock screen and overview show its still frame | `LocalWallpaper.qml` (`showsGifs`, `awww`) |
| Night light | Turning it on tints the screen and changing the temperature applies; off restores | `LocalBackend.qml` (`hyprsunset`) |
| Lock | Lock from the power menu, `SUPER+L` if bound, idle and before suspend; unlocking with the password works | `shell.qml` (`WlSessionLock`), `LockScreen.qml` |
| Idle | Lock and screen-off after the configured times; caffeine and media playback prevent them | `IdleMonitor.qml` (Quickshell `IdleMonitor`), `IdleService.qml` |
| Screen off | `berserker screen off` / `on` | `backend/cmd/berserker/standalone.go` (`hyprctl dispatch`, Lua form first) |
| Binds | `~/.config/berserker/hyprland.lua` lists the binds; they work after login; Settings > Binds marks keys Hyprland already uses | `ShellKeybinds.qml` (`hyprctl binds -j` key names and modmasks) |
| Look | Settings > Compositor changes (gaps, borders, rounding, blur) apply after Hyprland reloads; in a VM blur and shadows stay off | `CompositorConfig.qml`, `ShellKeybinds.hyprlandLook` |
| Log out | Power menu log out exits Hyprland | `HyprlandWm.dispatch("exit")` |
| Screen recording | Screen, region and window (portal picker) recordings, with and without audio, land in `~/Videos/Recordings`; stop from the bar or the shortcut | `LocalRecorder.qml` (`gpu-screen-recorder`; needs a real GPU, so not in a VM without one) |
| OCR and QR | Tools menu OCR copies the text in a region; QR copies a code's content | `LocalOcr.qml` (`tesseract`, `zbarimg`, region from `LocalScreenshot.grab`) |
| Colour picker | Tools menu picker copies the picked colour and shows it in a notification | `LocalBackend.pickColor` (`hyprpicker`) |
| Mirror | Tools menu mirror shows the webcam | `MirrorWindow.qml` (QtMultimedia) |
| Wallpaper colours | Picking a scheme in the Wallpapers tab recolours the shell from the wallpaper; picking a preset switches back | `LocalWallpaper.qml` (`matugen`) |
| Power profiles | With `power-profiles-daemon` running, the profile switcher lists and sets profiles | `LocalPowerProfile.qml` (`powerprofilesctl`) |
| Hack mode | On by default in a VM. On drops animations, blur and shadows after the reload and keeps gaps and rounding; off restores the look and stays off after logging back in | `LocalHackMode.qml`, `CompositorConfig.qml` |
| Link previews | Copying a web link shows its preview in the clipboard history | `LocalLinkPreview.qml`, `LinkPreviewParse.js` |

## Results of the first live run

On 2026-12-19, on Hyprland 0.57.2 (bare metal, Intel Tiger Lake, one
1920x1080 HDMI monitor at scale 1), with Berserker 0.2.0 and fixes that went into 0.2.1. The rows
were driven from a terminal: IPC calls into the running shell, `grim`
screenshots and `hyprctl` checks. No real clicks were possible (there's no
pointer-injection tool without root).

- **Pass:** Startup, Workspaces, Windows, Notifications, Launcher,
  Clipboard, Emoji, Screenshots, Wallpaper, Per-monitor wallpaper (set and
  cleared on one monitor), GIF wallpaper, Night light, Lock (lock and
  unlock over IPC), Look, Screen recording (screen, region, audio), OCR
  and QR, Wallpaper colours, Power profiles (hidden without the daemon),
  Game mode (now hack mode), Link previews, Screen off, `berserker wallpaper -monitor`,
  the Lua window move used by the overview drag (one monitor).
- **Fixed in 0.2.1:** focused monitor and window empty at startup (no
  module opened), overview previews (window geometry read as 0x0), night
  light not starting, night light and caffeine not restored, notifications
  dropped after a quick restart, recording without a VA-API driver.
- **Checked by hand afterwards:** every remaining row (overview drag,
  multi-monitor, tray, idle, log out, colour picker, mirror, window
  recording, typed unlock, Super tap) works.

## Assumptions

Confirmed on the live session:

- `Hyprland.dispatch()` takes the `hl.dsp.*` Lua strings when Hyprland
  reports `usingLua`: focus, move to workspace, close and relative
  workspace switching all worked.
- `hyprctl binds -j` reports `modmask` and `key` the way `ShellKeybinds`
  compares them (`modmask|lower-case key`): the conflicts it found match
  the edition's binds.
- Hyprland accepts the generated `hl.bind` (including `release = true`)
  and `hl.config` calls with no config errors.

Confirmed by hand afterwards:

- A release bind on a modifier (`SUPER + Super_L`, `release = true`) fires
  only on a clean tap of Super, as `--release` does on i3.
- Focus history (`focusHistoryID`) updates soon enough after the refresh
  that follows each event for the dock and the Alt-Tab order.
