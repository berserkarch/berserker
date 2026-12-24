# PROJECT KNOWLEDGE BASE

**Generated:** 2026-03-01
**Framework:** QtQuick / Quickshell
**Language:** QML / JavaScript

## TARGET DISTRO: Berserk Arch

Berserker is the desktop shell for **Berserk Arch** (https://berserkarch.org), the
maintainer's own security-focused, Arch-based distro. Its **i3 (X11)** edition is a
first-class target, not only Wayland. Before changing defaults, dependencies,
links or packaging, read `docs/berserkarch.md`. It covers the repos, desktop
editions, what `berserk-config-i3wm` ships, the `berserk` package manager (don't
reuse that name) and what follows for the shell.

- Wayland-only features need an X11 path or must be hidden on X11 (`Platform.isX11`).
- **XFCE (X11)** is the third shipped session (since 0.2.3, 2026-12-21): `Platform.isXfce` is X11 plus `XDG_CURRENT_DESKTOP` containing XFCE,
  so `isX11` stays true there and the generic X11 code runs. Where XFCE has
  its own tool, wrap it instead of the i3 one: xfdesktop (wallpaper via
  `xfconf-query`), xfconf `xfce4-keyboard-shortcuts` (binds), `xflock4`,
  xfce4-power-manager/xfce4-screensaver (idle, caffeine), `xfce4-session-logout`.
  Berserker replaces xfce4-panel, polybar and xfce4-notifyd. The edition
  `berserk-config-xfce` 0.6.0 (source: `berserk-config-xfce/` in the
  `berserk-core-src` repo, GitLab `berserkarch/berserk-packages/berserk-core-src`) depends on `berserker>=0.2.3` and starts it from
  `/etc/xdg/autostart/berserker.desktop`, whose script runs `berserker
  install xfce` (panel out of the session) first. Checklist in
  `docs/xfce-testing.md`, edition notes in `docs/xfce-edition.md`.
- Prefer tools the distro already ships: `i3lock-color`, `brightnessctl`, `maim`,
  `xdotool`, `nmcli`, `playerctl`, `feh`, `xclip`, `xprintidle`. Berserker is the
  notification server (no dunst) and the locker (no xss-lock).
- X11 code lives in `modules/services/X11*.qml` (`X11Wm`,
  `X11WindowPreviews`, `X11Stacking`), the shared `Local*.qml` and
  `ShellKeybinds.qml` services and
  `LocalBackend.qml`, which answers every `BackendService` call by wrapping
  tools. There is no daemon: the Go daemon was removed.
- Hyprland runs the same way: plain Quickshell. `Platform.standalone`
  (X11 or Hyprland) means "a supported session"; `Platform.isX11` /
  `Platform.isHyprland` mean "wraps that platform's tools". Window and workspace state comes from
  `HyprlandWm.qml` on `Quickshell.Hyprland`. The `Local*` services
  (clipboard, notifications, screenshots, wallpaper, recording, OCR, power
  profiles, ...) serve both platforms and switch tools by platform. `HyprlandWm` translates the classic
  dispatcher strings to `hl.dsp.*` Lua when Hyprland runs a Lua config.
  Hyprland is the only Wayland target: Niri and Mango are out of scope.
- **Wrap tools, don't rewrite them.** Glue lives in QML (`Process` + a tool),
  or in a stateless `berserker <command>` when logic deserves Go tests; never
  a daemon, never a reimplementation of what a distro tool or Quickshell
  module already does.
- **No AUR dependencies.** Use Arch's `core`/`extra`, then `chaotic-aur`; bundle
  anything else in the repo (the Phosphor icon font is in `assets/fonts/phosphor`).
  Check new dependencies with `pacman -Sp --print-format %r <pkg>` and list them in `packages.txt`.
- Branding: About → https://berserkarch.org, Donate → https://thehackersbrain.dev.

## STABILITY: BERSERKER SHIPS, DON'T BREAK IT

Berserker is in daily use: it is the default shell of Berserk Arch's **i3
edition**, **Hyprland edition** (both since 0.2.2, 2026-12-19) and **XFCE
edition** (since 0.2.3, 2026-12-21). Every
change must keep both working. Treat these as rules, not suggestions:

- **Shared code affects both sessions.** `shell.qml`, `config/`, `LocalBackend`,
  the `Local*` services, `BerserkerctlService`, `ShellKeybinds`, `Platform` and
  most UI run on i3 *and* Hyprland. A change made for one session must be
  checked on the other too. Put session-specific behaviour behind
  `Platform.isX11` / `Platform.isHyprland`, never in the shared path.
- **Users' files are a contract.** Config keys (`~/.config/berserker/config/*.json`),
  presets, `binds.json`, `states.json`, `wallpaper.json`, notification history
  and pinned apps must keep loading after an upgrade. Don't rename or remove
  a key or change its meaning without reading the old form too (a migration);
  new keys get defaults so old files keep working.
- **The editions depend on these; keep them stable:** the `berserker` command
  and its subcommands and flags, the IPC targets and functions (used in
  users' keybinds), `~/.config/berserker/i3-binds.conf` and `hyprland.lua`
  (paths and the include lines), `/usr/share/berserker/assets/i3/berserker.conf`,
  and starting with plain `berserker`. Changing any of these also needs a
  change in `berserk-config-i3wm` / `berserk-config-hyprland`.
- **Dependencies:** adding, dropping or swapping a tool changes every user's
  install. Keep the PKGBUILD and `packages.txt` in step and say so in the summary.
  A tool only one session uses goes in that session's split package
  (`berserker-x11` or `berserker-wayland`), and its use stays gated by
  session in the code; a tool every session uses goes in `berserker`.
- **A breaking change needs the maintainer's OK first.** If one is
  unavoidable, ask before making it, say exactly what breaks and for whom,
  add a migration where possible, and bump the version.
- **Check before calling a change done:** `qmllint` on the changed QML (no
  syntax errors in any file), `cd backend && go vet ./... && go test ./...`,
  and the whole shell loaded from the checkout on the session you're on, in
  a scratch `HOME` with stand-ins for tools that change the real desktop
  (`feh`, `gammastep`, `xset`, `i3lock`, WM reloads). Open the panels you
  touched through `qs ipc --pid <pid> call berserker run <panel>` and read
  the log. Say plainly which session was *not* tested.

## OVERVIEW
Berserker is a highly customizable desktop shell built with Quickshell, for X11 (i3) and Hyprland. It is plain Quickshell plus existing tools; Berserk Arch ships it as the default shell of its i3 and Hyprland editions; both work (Hyprland since 2026-12-19, checklist in `docs/hyprland-testing.md`, open items in `TODO.md`), so read STABILITY above before changing anything. It provides a unified panel (bar, dock, notch), dashboard, lockscreen, desktop widgets, and notification system, driven by a reactive JSON configuration system. Multi-monitor support via `Variants` on `Quickshell.screens`.

## STRUCTURE
```
./
├── config/               # Config singleton + JSON defaults (see config/AGENTS.md)
│   └── defaults/*.js     # Blueprint for each config domain (bar, theme, system, etc.)
├── modules/
│   ├── bar/              # Panel widgets: clock, systray, workspaces, indicators
│   ├── components/       # Reusable UI primitives + GLSL shaders (55 files)
│   ├── corners/          # Rounded screen corners overlay
│   ├── desktop/          # Desktop background + icon grid
│   ├── dock/             # App dock (standalone or integrated into bar)
│   ├── frame/            # Screen border/glow effect
│   ├── globals/          # GlobalStates.qml — transient runtime state
│   ├── lockscreen/       # Wayland: WlSessionLock + PAM. X11: i3lock-color via LockscreenService
│   ├── notch/            # Dynamic island UI (launcher, dashboard, notifications)
│   ├── notifications/    # Notification popup system + history
│   ├── services/         # Backend singletons (30+): Battery, Network, etc.
│   ├── shell/            # UnifiedShellPanel + ReservationWindows + OSD
│   ├── theme/            # Colors, Icons, Styling singletons + app generators
│   ├── tools/            # Screenshot, screen recording, mirror, color picker
│   └── widgets/          # Complex overlays: dashboard, launcher, overview, etc.
│       ├── config/       # Standalone settings window
│       ├── dashboard/    # Main hub: controls, metrics, clipboard, notes
│       ├── defaultview/  # Notch idle content (compact player, notification indicator)
│       ├── launcher/     # App search + multi-tab launcher
│       ├── overview/     # Mission Control workspace overview
│       ├── powermenu/    # Lock, logout, shutdown actions
│       ├── presets/      # Theme/layout preset switcher
│       └── tools/        # Quick utility access (OCR, recording, etc.)
├── assets/               # Presets (Berserker Default, Liquid Glass), i3 snippet, fonts, sounds
├── scripts/              # google_lens.sh
├── backend/              # Go `berserker` binary: launcher (starts qs once) + CLI over Quickshell IPC; no daemon
├── packaging/arch/       # PKGBUILD + berserker.install (post-install notes; built by `make pkg`)
└── shell.qml             # Entry point: ShellRoot, Variants, service init
```

## WHERE TO LOOK
| Task | Location | Notes |
|------|----------|-------|
| **Entry Point** | `shell.qml` | `ShellRoot` → `Variants` per screen for each layer |
| **Config Logic** | `config/Config.qml` | >3100 lines. `FileView` + `JsonAdapter` persistence |
| **Transient State** | `modules/globals/GlobalStates.qml` | Window visibility, active modes, runtime flags |
| **Services** | `modules/services/*.qml` | 30+ singletons. System integration layer |
| **Theme/Colors** | `modules/theme/Colors.qml` | Watches `~/.cache/berserker/colors.json` reactively |
| **Styling** | `modules/theme/Styling.qml` | `radius()`, `fontSize()`, `getStyledRectConfig()` |
| **UI Primitives** | `modules/components/` | `StyledRect`, `BarPopup`, `SearchInput`, shaders |
| **Dashboard** | `modules/widgets/dashboard/` | Tabbed hub with LRU lazy-loading |
| **Launcher** | `modules/widgets/launcher/LauncherView.qml` | Unified search: apps, clipboard, emoji |
| **Bar Layout** | `modules/bar/BarContent.qml` | Auto-hide, horizontal/vertical, widget groups |
| **Notch** | `modules/notch/Notch.qml` | Dynamic island with StackView navigation |
| **Overview** | `modules/widgets/overview/` | Mission Control workspace view |
| **Lockscreen** | `modules/lockscreen/LockScreen.qml` (Wayland), `modules/services/LockscreenService.qml` (X11) | Wayland: PAM + `WlSessionLockSurface`. X11: `x11LockCommand()` builds the `i3lock-color` command from theme colours |
| **Idle / sleep** | `modules/services/IdleService.qml`, `LocalBackend.qml` | X11: `xprintidle` steps, logind sleep inhibitor and `Lock` signal |
| **i3 / Hyprland / XFCE binds** | `modules/services/ShellKeybinds.qml`, `config/KeybindActions.js` | Writes `~/.config/berserker/i3-binds.conf` or `hyprland.lua` (`hl.bind`), or on XFCE xfconf `/commands/custom/*` entries marked `berserker-bind`; skips keys the WM already binds |
| **First-run config** | `config/Config.qml` (`presetDir`) | Copies `assets/presets/Berserker Default/` into the user's config |
| **Notifications** | `modules/notifications/` | Popup system + delegate + history |
| **Adding Config** | `config/defaults/*.js` + `Config.qml` | Always update both when adding keys |

## CODE MAP

| Symbol | Type | Location | Role |
|--------|------|----------|------|
| `Config` | Singleton | `config/Config.qml` | Central config store. Reactive to JSON file changes |
| `GlobalStates` | Singleton | `modules/globals/GlobalStates.qml` | Shared runtime state (non-persistent) |
| `Visibilities` | Singleton | `modules/services/Visibilities.qml` | UI visibility/layering manager per screen |
| `Colors` | Singleton | `modules/theme/Colors.qml` | Dynamic color palette from JSON |
| `Styling` | Singleton | `modules/theme/Styling.qml` | Shared style utilities (radius, font, variants) |
| `Icons` | Singleton | `modules/theme/Icons.qml` | Phosphor-Bold icon font character map |
| `StyledRect` | Component | `modules/components/StyledRect.qml` | Base themed container (300+ usages) |
| `GradientCache` | Singleton | `modules/components/GradientCache.qml` | GPU texture sharing optimization |
| `UnifiedShellPanel` | Component | `modules/shell/UnifiedShellPanel.qml` | Full-screen `PanelWindow` for Bar + Notch + Dock |
| `ShellRoot` | Component | `shell.qml` | Root window. `Variants` per screen |
| `BerserkerctlService` | Singleton | `modules/services/BerserkerctlService.qml` | Window manager state for the UI, from `X11Wm` (X11) or `HyprlandWm` (Hyprland) |
| `BackendService` | Singleton | `modules/services/BackendService.qml` | `call()` / `addSubscription()` front for `LocalBackend` |
| `StateService` | Singleton | `modules/services/StateService.qml` | JSON persistence for session state |
| `FocusGrabManager` | Singleton | `modules/services/FocusGrabManager.qml` | Input focus coordination |

## CONVENTIONS
- **Singletons**: `pragma Singleton` + `Singleton { id: root }` for all services and global state.
- **Imports**: `import qs.modules.*` namespace. Resolved by Quickshell's module system, not `qmldir` files.
- **Persistence**: `FileView` watches JSON on disk; `JsonAdapter` creates bidirectional QML bindings.
- **Formatting**: 4-space indent.
- **Defaults**: New config keys MUST have entries in `config/defaults/*.js`.
- **Multi-monitor**: `Variants { model: Quickshell.screens }` pattern for per-screen instances.
- **StyledRect variants**: Use `"pane"`, `"popup"`, `"common"`, `"internalbg"`, `"focus"` for containers.
- **Null safety**: Always null-check nested properties in QML to avoid `TypeError: Value is undefined`.
- **Bulk config**: Use `root.pauseAutoSave` when updating multiple Config properties at once.
- **Service init**: Critical services init on next tick via `Qt.callLater`; non-critical deferred 2s (see `shell.qml:280-302`).
- **Async safety**: Use `Qt.callLater()` when modifying lists inside process handlers.

## ANTI-PATTERNS (THIS PROJECT)
- **Hardcoding**: NEVER hardcode colors/sizes. Use `Config.theme.*`, `Config.bar.*`, `Colors.*`, `Styling.*`.
- **Direct Config Props**: AVOID modifying `Config` properties directly; they are bound to `JsonAdapter`.
- **Global Pollution**: Do not add properties to `root` in `shell.qml`. Use `GlobalStates`.
- **Raw JS Objects**: `JSON.parse()` results have NO QML signals. Never use them in `Connections` blocks.
- **Missing Defaults**: NEVER add a config key without updating `config/defaults/*.js`.
- **StyledRect bypass**: NEVER create raw `Rectangle` containers. Use `StyledRect` with a variant.

## COMMANDS
```bash
# Build the berserker binary (outputs ./berserker at repo root, gitignored)
make build
# Build and start the shell (berserker starts qs once)
make run

# Run the checkout directly with Quickshell
qs -p .
# Or the installed binary against the checkout:
BERSERKER_SHELL=$PWD berserker

# Arch package into dist/ (make pkg-sign also signs it). A release with code
# changes raises the version (`version` and pkgver in packaging/arch/PKGBUILD,
# pkgrel back to 1); a packaging-only change raises pkgrel.
# berserker.install only prints setup notes.
make pkg
```

## NOTES
- **Defaults live in the preset.** On first start `Config.qml` copies `assets/presets/Berserker Default/*.json` into `~/.config/berserker/config/`; `config/defaults/*.js` only fills in missing keys. To change a default, change the preset (and keep `defaults/*.js` in step). **Presets and updates:** `PresetsService` compares the live config with `~/.local/state/berserker/preset-base/` (the config as last applied) after every save and at startup; the decisions are in `PresetSync.js`. A change on a shipped preset creates "<name> (Custom)", later ones are saved into it, and a changed shipped preset is applied at startup to users who are on it unmodified. A new key in a preset-held config file must be in the adapter and in `config/defaults/*.js`, or changes to it go unnoticed.
- A running shell writes its in-memory config back to disk: edit a user's config files only while no old shell is running, or the edit can be overwritten.
- `Config.qml` is >3100 lines. Modify with care; use `pauseAutoSave` for bulk edits.
- Large files (>1000 lines): `ClipboardTab`, `NotesTab`, `TmuxTab`, `BindsPanel`, `ShellPanel`, `PresetsTab`, `ThemePanel`, `LauncherView`.
- The `qs.` import prefix is a Quickshell VFS construct, not a physical directory.
- `screenshotToolMode` in `GlobalStates.qml` is **DEPRECATED**.
- The AI assistant (sidebar, providers, API key store) was removed on purpose; don't bring it back.
- The `berserker` CLI reaches the running shell through Quickshell's IPC (`qs ipc call <target> ...`): targets `berserker` (run/toggle), `lockscreen`, `brightness`, `wallpaper`, `preset`, `notifications`, `suspend`, `pomodoro`. `qs ipc -p <dir>` picks instances by shell ID, so with two shells running (installed + checkout) it can reach the wrong one; use `--pid`.
- `berserkerctl` and the Go daemon are gone (removed 2026-12-19); some names (`BerserkerctlService`, `BerserkerctlBackend`) remain as plain QML services. Features offer what the wrapped tool supports, per platform: wallpapers are images with `feh` and images plus GIFs with `awww`; there are no video wallpapers and the shell never draws the wallpaper. Desktop icons (`modules/desktop/`) are not loaded in either session; whether to keep them is undecided.
- **Hyprland edition**: `berserk-config-hyprland` 0.3.0+ depends on `berserker`, starts it from its shared `init.lua` and loads `~/.config/berserker/hyprland.lua` there (skipped when the user's own `hyprland.lua` loads it), with the Berserker Default look as its own. `berserker install`/`remove` (session auto-detected) are only for users' own configs. The edition's source is `berserk-config-hyprland/` in the `berserk-core-src` repo (GitLab `berserkarch/berserk-packages/berserk-core-src`).
- **Quickshell.Hyprland quirks** (found live): `HyprlandMonitor.focused`, `HyprlandToplevel.activated` and `Hyprland.activeToplevel` are empty until focus first moves (compare against `Hyprland.focusedMonitor` instead); lists inside `lastIpcObject` are Qt sequences, so `Array.isArray` is false (use `HyprlandWm.pair()`). Don't bind a `Process`'s `running` and `command` to the same property: `running` can win and start the old command.
- **Testing live without the user**: run a scratch copy of the checkout with a temporary `IpcHandler` whose function evals an expression, drive it with `qs ipc -p <copy> call ...`, and check with `grim` and `hyprctl`. Stop it with `kill -9`: `qs kill` sometimes crashes Quickshell (an Arch Qt-mismatch problem, not Berserker's), and its crash handler starts the shell again.
- The changelog is `CHANGELOG.md` (Keep a Changelog format). Update it only when the user asks.

- Some projects to keep in mind for reference:
  - duxlabs-dev/dux-shell: https://github.com/duxlabs-dev/dux-shell
  - Noctalia: https://github.com/noctalia-dev/noctalia-shell
  - end-4 Dotfiles: https://github.com/end-4/dots-hyprland
  - Hyprland: https://github.com/hyprwm/hyprland
