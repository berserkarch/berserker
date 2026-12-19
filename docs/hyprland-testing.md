# Testing Berserker on Hyprland

Berserker's Hyprland support (standalone, like i3: see `AGENTS.md`) was
written without a Hyprland session to run it in. Hyprland can't run nested
in this VM's i3 session: the X server has no DRI3, so a nested compositor
gets no GPU device and Hyprland's backend fails to start. The test needs a
real Hyprland login (pick Hyprland in SDDM, or run `start-hyprland` on a
TTY).

## Setting up a test session

`berserk-config-hyprland` conflicts with `berserk-config-i3wm`, so on an
i3 install, point Hyprland at the edition's files from a clone instead of
installing the package:

1. Install `hyprland` and Berserker's Hyprland tools: `grim wl-clipboard
   wtype awww hyprsunset` (all in `extra`), and a Berserker built from this
   branch (`make pkg`, then `sudo pacman -U dist/berserker-*.pkg.tar.zst`):
   older packages don't detect Hyprland.
2. Make `~/.config/hypr/hyprland.lua` from the edition's
   `config/user/hypr/hyprland.lua`, with its two
   `/usr/share/berserkarch/configs/hyprland/` paths pointing at the clone's
   `config/share/hyprland/`.
3. In the clone's `config/share/hyprland/berserk/init.lua` (or a copy),
   replace `hl.exec_cmd("waybar")` with `hl.exec_cmd("berserker")`, and in
   `extra.lua` drop `dunst` and the two `cliphist` lines. This is the
   change proposed for the edition in `docs/berserkarch.md`.
4. Run `berserker install hyprland`: it adds Berserker's include line at the
   end of `~/.config/hypr/hyprland.lua` (`berserker remove hyprland` takes it
   out). By hand, the line is:

   ```lua
   pcall(dofile, (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/berserker/hyprland.lua")
   ```

To read the shell's log, start it from a terminal inside Hyprland instead:
`qs kill -p /usr/share/berserker; qs -p /usr/share/berserker` (or `qs -p .`
in a checkout).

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
| Game mode | Turning it on drops animations, blur, shadows, gaps and rounding after the reload; off restores the look | `LocalGameMode.qml`, `CompositorConfig.gameModeExpression` |
| Link previews | Copying a web link shows its preview in the clipboard history | `LocalLinkPreview.qml`, `LinkPreviewParse.js` |

## Unverified assumptions

- `Hyprland.dispatch()` with `hl.dsp.*` Lua strings when Hyprland reports
  `usingLua`, as axctl does over the same socket.
- `hyprctl binds -j` reports `modmask` and `key` the way `ShellKeybinds`
  compares them (`modmask|lower-case key`).
- A release bind on a modifier (`SUPER + Super_L`, `release = true`) fires
  only on a clean tap of Super, as `--release` does on i3.
- Focus history (`focusHistoryID`) updates soon enough after the refresh
  that follows each event for the dock and the Alt-Tab order.
