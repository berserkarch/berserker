pragma Singleton

import QtQuick
import Quickshell
import qs.modules.globals
import Quickshell.Io

/**
 * Centralized state management service.
 * Handles persistent state storage for all services.
 * Writes go through LocalBackend (config.stateSet), the one writer of
 * states.json, so they can't race with LocalGameMode writing the same file.
 *
 * Consumers should restore persisted values via `initializedChanged`
 * (and a `Component.onCompleted` defensive check), NOT via one-shot
 * Timers: the load is async and can exceed timer thresholds on cold
 * start. `stateLoaded` is kept for compat.
 */
Singleton {
    id: root

    property string stateFile: Platform.standalone ? Platform.stateHome + "/berserker/states.json" : Quickshell.statePath("states.json")
    property var state: ({})
    property bool initialized: false

    signal stateLoaded()

    // Reactive copy of the systray icons pinned to the bar. Every other
    // icon lives in the overflow popup, so new tray apps start hidden.
    // Lives here instead of the config so preset switches and config
    // resets don't spill the icons out of the overflow popup
    property var systrayPinned: []

    onInitializedChanged: {
        if (!initialized)
            return;
        const stored = get("systrayPinned", null);
        systrayPinned = Array.isArray(stored) ? stored : [];
    }

    onSystrayPinnedChanged: {
        if (initialized)
            set("systrayPinned", systrayPinned);
    }

    /**
     * Get a value from state
     * @param key - The state key
     * @param defaultValue - Default value if key doesn't exist
     * @return The stored value or defaultValue
     */
    function get(key, defaultValue) {
        if (key === undefined || key === null) return defaultValue;
        if (root.state[key] !== undefined) {
            return root.state[key];
        }
        return defaultValue;
    }

    /**
     * Set a value in state and persist it through LocalBackend.
     * @param key - The state key
     * @param value - The value to store
     */
    function set(key, value) {
        if (!root.initialized) {
            console.warn("StateService: Attempted to set state before initialization");
            return;
        }
        root.state[key] = value;
        BackendService.call("config.stateSet", {key: key, value: value});
    }

    /**
     * Save current in-memory state to disk (whole-document merge).
     */
    function save() {
        if (!root.initialized) return;
        BackendService.call("config.statesSet", {data: root.state});
    }

    /**
     * Load state from disk through LocalBackend.
     */
    function load() {
        BackendService.call("config.statesGet", {}, (result, error) => {
            if (error) {
                console.warn("StateService: Failed to load state:", error);
                root.state = {};
            } else if (result && typeof result === "object") {
                root.state = result;
            } else {
                root.state = {};
            }
            if (!root.initialized) {
                root.initialized = true;
                root.stateLoaded();
            }
        });
    }

    /**
     * Clear all state
     */
    function clear() {
        root.state = {};
        save();
    }

    // Auto-load on creation
    Timer {
        interval: 50
        running: true
        repeat: false
        onTriggered: {
            if (!root.initialized) {
                root.load();
            }
        }
    }
}
