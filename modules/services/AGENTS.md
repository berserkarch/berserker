# SERVICES KNOWLEDGE BASE

## OVERVIEW
Backend singletons bridging Wayland protocols, X11 tools (nmcli, upower, wpctl, etc.) to the QML UI layer. 30+ services following a "Reactive Singleton" pattern — internal state derived from async system calls, exposed as QML properties.

## WHERE TO LOOK
| Task | Location | Notes |
|------|----------|-------|
| **Audio/Volume** | `Audio.qml` | PipeWire/PulseAudio via `wpctl`. Sink/source management |
| **Network/WiFi** | `NetworkService.qml` | `nmcli` wrapper. WiFi scanning, connection, status |
| **Battery/Power** | `Battery.qml` | UPower integration. Percentage, charging state, time remaining |
| **Bluetooth** | `BluetoothService.qml` | Device listing, connect/disconnect |
| **Brightness** | `Brightness.qml` | Per-monitor brightness via `brightnessctl` |
| **Clipboard** | `ClipboardService.qml` | Clipboard history UI over `LocalClipboard` (`xclip` / `wl-clipboard`); link previews from `LocalLinkPreview` |
| **Media** | `MprisController.qml` | MPRIS D-Bus player control |
| **Notifications** | `Notifications.qml` | D-Bus notification server with persistence |
| **System Monitor** | `SystemResources.qml` | CPU, RAM, temps and disks from `/proc`, hwmon and `df`; GPUs through `nvidia-smi` and DRM sysfs |
| **Compositor** | `BerserkerctlService.qml` | Window manager state and `dispatch()`: `X11Wm` on X11, `HyprlandWm` on Hyprland (focus from `Hyprland.focusedMonitor`/`activeToplevel`, not the per-object flags, which start empty) |
| **Visibility** | `Visibilities.qml` | Per-screen UI visibility/layering orchestration |
| **State** | `StateService.qml` | JSON persistence for session state (tab positions, etc.) |
| **Focus** | `FocusGrabManager.qml` | Input focus coordination across overlays |
| **Desktop** | `DesktopService.qml` | Desktop icon grid positioning and management |
| **App Search** | `AppSearch.qml` | Application indexing for launcher |
| **Weather** | `WeatherService.qml` | Forecast, sunrise/sunset, day/night detection |
| **Keybinds** | `GlobalShortcuts.qml` | Compositor-level keybind management |
| **X11: windows** | `X11Wm.qml`, `X11Stacking.qml` | EWMH state and actions for i3 and other X11 WMs |
| **Shell binds** | `ShellKeybinds.qml` | Writes `~/.config/berserker/i3-binds.conf` (i3) or `hyprland.lua` (Hyprland), reloads the WM after the save; on XFCE sets xfconf shortcuts (`sh -c '...' berserker-bind`), never a bare `Super_L` (it blocks xfwm4's Super keys): a tap runs through `xcape` (Super_L -> `XF86Launch5`) |
| **Standalone: clipboard** | `LocalClipboard.qml` | History; X11 `xclip` + `clipnotify`, Hyprland `wl-paste --watch` + `wl-copy` |
| **Standalone: notifications** | `LocalNotifications.qml` | Takes over the notification bus from dunst/mako; leaves another Quickshell alone, but waits up to 3 s for a restarting one to let go |
| **Standalone: screenshots** | `LocalScreenshot.qml` | X11 `maim`, Hyprland `grim`; frozen-frame crops with ImageMagick |
| **X11: previews** | `X11WindowPreviews.qml` | Overview window grabs |
| **Standalone: wallpaper** | `LocalWallpaper.qml` | X11 `feh`, XFCE xfdesktop (`xfconf-query -c xfce4-desktop`), Hyprland `awww`; `theme.x11WallpaperDirs`; per-monitor wallpapers (`perScreenWallpapers`: feh's one-file-per-Xinerama-monitor, `awww img -o`); GIFs on Hyprland only; wallpaper colours with `matugen` when no preset is set |
| **Standalone: recording** | `LocalRecorder.qml` | `gpu-screen-recorder` (`-fallback-cpu-encoding yes` without VA-API); X11 records the focused window where Wayland uses the portal |
| **Standalone: OCR / QR** | `LocalOcr.qml` | `tesseract` and `zbarimg` on a region grabbed by `LocalScreenshot` |
| **Standalone: power profiles** | `LocalPowerProfile.qml` | `powerprofilesctl` (optional `power-profiles-daemon`) |
| **Standalone: hack mode** | `LocalHackMode.qml` | On by default in VMs (`Platform.isVm`); the user's choice is `hackMode` in `states.json` and wins. UI reads `Config.hackMode`; new shadows and looping animations must turn off with it. On Hyprland `CompositorConfig` drops animations, blur and shadows |
| **Standalone: link previews** | `LocalLinkPreview.qml` | oEmbed for YouTube and X, OpenGraph tags (`LinkPreviewParse.js`) otherwise |
| **Standalone: backend** | `LocalBackend.qml` | Answers BackendService calls: routes `<prefix>.*` to the `Local*` services above (`routes`), and runs weather, night light, caffeine, network, the colour picker (`xcolor` / `hyprpicker`), the sleep inhibitor and logind `Lock` itself |
| **Lock / idle** | `LockscreenService.qml`, `IdleService.qml`, `IdleMonitor.qml` | X11: `i3lock-color`, `xprintidle`. XFCE: `xflock4`; idle left to xfce4-power-manager/xfce4-screensaver (`IdleService.sessionHandlesIdle`). Hyprland: `WlSessionLock`, Quickshell's `IdleMonitor` |

## CONVENTIONS
- **Singleton pattern**: `pragma Singleton` + `Singleton { id: root }` root component.
- **System access**: Prefer `Quickshell.Io.Process` with `SplitParser` for line-by-line stdout handling.
- **Naming**: Properties in camelCase (`wifiEnabled`, `isCharging`). Methods: `update()` for polling, `toggleX()` for booleans. Signals: past-tense or action-based (`initDone`, `discard`).
- **Persistence**: `FileView` for direct JSON manipulation. Reference `Config` for global settings; keep service-specific state local.
- **Async safety**: `Qt.callLater()` when modifying lists/models inside process handlers.
- **Self-init**: Services handle own lifecycle via `Component.onCompleted: update()`.
- **Error handling**: Always provide safe fallback values (`available: device !== null`).

## ANTI-PATTERNS
- Polling without a timer guard (use `Timer` with configurable intervals).
- Modifying list models synchronously inside `Process.onStdout` handlers.
- Creating new services without registering them in `shell.qml` init sequence.
