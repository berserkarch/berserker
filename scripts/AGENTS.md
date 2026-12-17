# SCRIPTS KNOWLEDGE BASE

## OVERVIEW
Remaining Bash utilities. All Python and most Bash logic has moved into the Go backend (`backend/`): services (`systemmonitor`, `sleep`, `weather`, `clipboard`, `network`, `brightness`, `config`, `linkpreview`, `screenshot`, `recorder`) and CLI subcommands (`colorpicker`, `ocr`, `qr`, `lockwall`, `thumbs`, `dthumbs`, `writeshader`). The scripts below are thin external-tool wrappers kept for compositor/tooling edge cases.

## WHERE TO LOOK
| Script | Language | Called By | Role |
|--------|----------|-----------|------|
| `google_lens.sh` | Bash | ToolsMenu / Screenshot svc | Google Lens image search (takes image path as $1) |
| `brightness_list.sh` | Bash | Go brightness cmd | Enumerates available brightness devices |

## MIGRATED (removed from scripts/)
| Former script | Go equivalent |
|---------------|---------------|
| `system_monitor.py` | `svc/systemmonitor` (IPC) |
| `weather.sh` | `svc/weather` (IPC) |
| `clipboard_watch.sh` | `svc/clipboard` watch (IPC) |
| `clipboard_check.sh`, `clipboard_insert.sh` | `svc/clipboard` native capture+insert (encrypted SQLite via ncruces driver) |
| `sleep_monitor.sh`, `loginlock.sh` | `svc/sleep` (IPC) |
| `daemon_priority.sh` | CLI `runShell()` |
| `link_preview.py` | `svc/linkpreview` (IPC) |
| `colorpicker.py` + old colorpicker path | CLI `berserker colorpicker` (DMS loupe, wlr-screencopy) |
| `lockwall.py` | CLI `berserker lockwall` |
| `thumbgen.py` | CLI `berserker thumbs` |
| `desktop_thumbgen.py` | CLI `berserker dthumbs` |
| `ocr.sh` | CLI `berserker ocr [langs]` |
| `qr_scan.sh` | CLI `berserker qr` |
| `wf-record.sh` | IPC `recorder.start/stop` (gpu-screen-recorder owned by backend) |

## CONVENTIONS
- **Communication**: Scripts output to stdout; QML reads via `Process` + `SplitParser` or `StdioCollector`.
- **Format**: Bash scripts output line-delimited text.
- **Dependencies**: Scripts assume tools are installed (`wl-paste`, `wl-copy`, `tesseract`, `brightnessctl`). The BerserkArch package (see packages.txt) handles dependencies. Screenshots/recording/colorpicker/OCR/QR no longer need grim, ImageMagick, zbar or slurp (region selection reuses the QML screenshot overlay; QR/barcodes decode in pure Go via gozxing).
- **Error handling**: Scripts should exit cleanly on missing tools; QML services provide fallback values.
