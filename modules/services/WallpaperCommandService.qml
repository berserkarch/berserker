pragma Singleton

import QtQuick
import QtQml
import Quickshell
import Quickshell.Io
import qs.modules.globals
import qs.config

// WallpaperCommandService is the `berserker wallpaper` command's side in
// the shell, reached through Quickshell's IPC (`qs ipc call wallpaper set
// '<json>'`). The JSON has the file path and optional scheme, oled and
// monitor overrides, applied through LocalWallpaper, the same manager the
// Wallpapers tab uses: feh (X11) or awww (Hyprland) set the file where it
// is, on every monitor or only the one named.
//
// `-oled` is a run-time toggle: it doesn't persist to the JSON config on
// disk, so Config's auto-save is paused while the value flips.
Singleton {
    id: root

    IpcHandler {
        target: "wallpaper"

        function set(payload: string): string {
            let data = null;
            try {
                data = JSON.parse(payload);
            } catch (e) {
                return "error: invalid JSON";
            }
            if (!data || typeof data.path !== "string" || data.path === "")
                return "error: missing path";
            if (!GlobalStates.wallpaperManager)
                return "error: the wallpaper manager is not ready";
            if (data.monitor) {
                const names = Quickshell.screens.map(s => s.name);
                if (names.indexOf(data.monitor) === -1)
                    return "error: no monitor named " + data.monitor + " (monitors: " + names.join(", ") + ")";
                if (!GlobalStates.wallpaperManager.perScreenSupported)
                    return "error: feh can't set one wallpaper per monitor in tile mode";
            }
            root.apply(data);
            return "ok";
        }
    }

    function apply(payload) {
        const manager = GlobalStates.wallpaperManager;
        if (typeof payload.scheme === "string" && payload.scheme !== "")
            manager.setMatugenScheme(payload.scheme);

        if (payload.oled !== undefined) {
            Config.pauseAutoSave = true;
            try {
                Config.theme.oledMode = payload.oled === true;
            } finally {
                Qt.callLater(() => { Config.pauseAutoSave = false; });
            }
        }

        manager.setWallpaper(payload.path, payload.monitor || null);
    }
}
