pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.modules.globals

// Hack mode for the standalone shell (X11, Hyprland), answering the
// hackmode.* calls: a lighter shell, for heavy work and slow graphics.
// Until the user picks a side it follows the machine: on in a virtual
// machine, off on hardware, with nothing saved. Their choice is saved in
// states.json ("hackMode") and always wins. The effects follow
// HackModeClient.toggled (Config.hackMode in the UI): no shell animations or
// shadows, slower bar gauges, and on Hyprland CompositorConfig turns off
// animations, blur and shadows.
Singleton {
    id: root

    // Set by LocalBackend: delivers "hackmode.state" to subscribers.
    property var notify: null

    function chosen() {
        return typeof LocalBackend.states.hackMode === "boolean";
    }

    function state() {
        // Before states.json is read, the user's choice isn't known yet
        if (!LocalBackend.statesRestored)
            return {enabled: false, automatic: false};
        if (root.chosen())
            return {enabled: LocalBackend.states.hackMode, automatic: false};
        return {enabled: Platform.isVm, automatic: Platform.isVm};
    }

    // Also called by LocalBackend once states.json is read.
    function publish() {
        if (root.notify)
            root.notify("hackmode.state", root.state());
    }

    function setEnabled(value, reply) {
        LocalBackend.states.hackMode = value === true;
        LocalBackend.saveStates();
        root.publish();
        reply(root.state(), undefined);
    }

    function call(method, params, reply) {
        switch (method) {
        case "hackmode.get":
            reply(root.state(), undefined);
            return;
        case "hackmode.set":
            root.setEnabled(params.enabled === true, reply);
            return;
        case "hackmode.toggle":
            root.setEnabled(!root.state().enabled, reply);
            return;
        default:
            reply(null, "not available in the standalone shell: " + method);
        }
    }

    // The VM check runs in the background, so its answer can come last
    Connections {
        target: Platform
        function onIsVmChanged() {
            root.publish();
        }
    }
}
