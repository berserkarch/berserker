# CONFIG KNOWLEDGE BASE

## OVERVIEW
Reactive, file-backed configuration system built on `Quickshell.Io`. Source of truth for all shell modules. Stores JSON in `~/.config/berserker/config/`. Gracefully handles missing/malformed files by falling back to hardcoded defaults.

## STRUCTURE
- **Config.qml**: Core singleton (>3100 lines). `FileView` monitors disk; `JsonAdapter` creates bidirectional QML bindings. Each module domain (bar, theme, dock, etc.) has its own `FileView`/`JsonAdapter` pair.
- **defaults/*.js**: JavaScript modules exporting a `data` object — the blueprint for initial file generation and validation baseline. Files: `bar.js`, `theme.js`, `compositor.js`, `dock.js`, `notch.js`, `desktop.js`, `overview.js`, `notifications.js`, `tools.js`, `lockscreen.js`, `system.js`, `weather.js`.
- **ConfigValidator.js**: Recursive `validate()` function for deep-merging user settings with defaults. Handles type coercion and constraint enforcement (e.g., `gradientType` must be `"linear"`, `"radial"`, or `"halftone"`).
- **pam/**: PAM configuration for lockscreen authentication.
- **KeybindActions.js**: action catalogue for Settings > Binds, plus the X11 filters (`isX11Bind`, `isShellBind`) that decide what goes into the i3 binds file.

## WHERE DEFAULTS COME FROM
On a user's first start, `Config.qml` copies the **Berserker Default** preset (`assets/presets/Berserker Default/*.json`, see `presetDir`) into `~/.config/berserker/config/`. The preset wins over `defaults/*.js`, which only supply keys missing from a file. Change a default in the preset and in `defaults/*.js` together. Existing users keep their copied files across package upgrades. `binds.json` is created on first start too; once its FileView reports the file, `repairKeybinds()` fills in missing binds and `ShellKeybinds` writes `i3-binds.conf` (or `hyprland.lua` on Hyprland).

## WHERE TO LOOK
| Task | Location | Notes |
|------|----------|-------|
| **Add config key** | `defaults/<domain>.js` + `Config.qml` | BOTH must be updated |
| **Validation logic** | `ConfigValidator.js` | Recursive `validate()` with type constraints |
| **Bootstrapping** | `Config.qml` (`Process` + `StdioCollector`, `presetDir`) | Detects missing JSON, copies it from the Berserker Default preset |
| **File sync** | `Config.qml` (`FileView`/`JsonAdapter` pairs) | Each domain has isolated persistence |
| **Bulk updates** | `Config.qml` (`pauseAutoSave`) | Prevents multiple disk writes during batch changes |
| **Load gating** | `Config.qml` (`initialLoadComplete`) | Guards components needing fully-initialized config |

## CONVENTIONS
- **Atomic defaults**: ALWAYS update `defaults/*.js` when adding new config keys.
- **Bind to Config**: UI elements bind to `Config.<module>.<property>`. Never use local state for persistent settings.
- **Auto-save**: `JsonObject` changes auto-persist via `FileView`. Use `root.pauseAutoSave` for bulk updates.
- **Reactive defaults**: Config access may occur during load/reload. Gate with `initialLoadComplete` if needed.
- **JSON formatting**: 4-space indent for human readability.

## ANTI-PATTERNS
- Adding a config key without a corresponding default in `defaults/*.js`.
- Modifying `Config` properties directly outside the `JsonAdapter` binding system.
- Reading config values before `initialLoadComplete` without a null guard.
