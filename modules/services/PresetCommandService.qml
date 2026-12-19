pragma Singleton

import QtQuick
import QtQml
import Quickshell
import Quickshell.Io

// The `berserker preset` command's side in the shell, reached through
// Quickshell's IPC (`qs ipc call preset ...`): load(name) applies a preset
// through PresetsService, list() returns the presets as JSON.
//
// This file is part of the modules/services dir, but it can't import the
// `qs.modules.services` namespace from inside itself: Quickshell treats
// that as a self-reference during the scan-all-files phase and aborts
// the singleton resolution. PresetsService is referenced unqualified
// because the namespace is already flat at the call site.
Singleton {
    id: root

    function load(name) {
        if (!name) return;
        PresetsService.loadPreset(name);
    }

    IpcHandler {
        target: "preset"

        function load(name: string): string {
            if (!name)
                return "error: no preset name";
            if (!PresetsService.presets.some(p => p.name === name))
                return "error: no preset named " + name;
            root.load(name);
            return "ok";
        }

        function list(): string {
            return JSON.stringify(PresetsService.presets.map(p => ({
                name: p.name,
                official: p.isOfficial === true,
                author: p.author || ""
            })));
        }
    }
}
