pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

// Game mode for the standalone shell (X11, Hyprland), answering the
// gamemode.* calls the Go daemon served: the switch is saved in
// states.json ("gameMode") and broadcast. Its effects follow
// GameModeClient.toggled: the shell's animations stop, and on Hyprland
// CompositorConfig writes a plain look (no animations, blur, shadows,
// gaps or rounding).
Singleton {
    id: root

    // Set by LocalBackend: delivers "gamemode.state" to subscribers.
    property var notify: null

    function enabled() {
        return LocalBackend.states.gameMode === true;
    }

    function setEnabled(value, reply) {
        LocalBackend.states.gameMode = value === true;
        LocalBackend.saveStates();
        if (root.notify)
            root.notify("gamemode.state", {enabled: root.enabled()});
        reply({enabled: root.enabled()}, undefined);
    }

    function call(method, params, reply) {
        switch (method) {
        case "gamemode.get":
            reply({enabled: root.enabled()}, undefined);
            return;
        case "gamemode.set":
            root.setEnabled(params.enabled === true, reply);
            return;
        case "gamemode.toggle":
            root.setEnabled(!root.enabled(), reply);
            return;
        default:
            reply(null, "not available in the standalone shell: " + method);
        }
    }
}
