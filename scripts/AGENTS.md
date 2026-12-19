# SCRIPTS KNOWLEDGE BASE

## OVERVIEW
`scripts/` holds the shell scripts that are easier to keep as files. Most tool
wrappers live inline in the QML services (`Process` + a tool) or in the
`berserker` binary's commands; there is no daemon.

## WHERE TO LOOK
| Script | Language | Called By | Role |
|--------|----------|-----------|------|
| `google_lens.sh` | Bash | ToolsMenu / Screenshot | Google Lens image search (takes image path as $1) |

## WHERE THE OLD SCRIPTS WENT
| Feature | Now |
|---------|-----|
| System monitor | `SystemResources.qml` (`/proc`, hwmon, `df`, `nvidia-smi`, DRM sysfs) |
| Weather, night light, caffeine, network, sleep inhibitor | `LocalBackend.qml` |
| Clipboard | `LocalClipboard.qml` (`xclip`/`clipnotify` on X11, `wl-clipboard` on Hyprland) |
| Link previews | `LocalLinkPreview.qml` + `LinkPreviewParse.js` |
| Colour picker | `LocalBackend.pickColor` (`xcolor` / `hyprpicker`) |
| OCR, QR | `LocalOcr.qml` (`tesseract`, `zbarimg`) |
| Screen recording | `LocalRecorder.qml` (`gpu-screen-recorder`) |
| Lock-screen frames, wallpaper/desktop thumbnails | `berserker lockwall` / `thumbs` / `dthumbs` (used only by the shell-drawn wallpaper and desktop icons) |

## CONVENTIONS
- Scripts print to stdout; QML reads it through `Process` + `StdioCollector` or `SplitParser`.
- The tools they call are package dependencies (`packages.txt`, the PKGBUILD).
- Exit cleanly when a tool is missing; the QML side keeps its fallback values.
