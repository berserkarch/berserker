pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.modules.globals

// Window manager state for Hyprland, read through Quickshell.Hyprland (its
// IPC sockets). The Hyprland counterpart of X11Wm: snapshot() returns the
// windows, workspaces and monitors in the shapes BerserkerctlService builds
// on X11, so the bar, dock and overview work unchanged. Actions go through
// Hyprland.dispatch, in the Lua form when Hyprland runs a Lua config.
Singleton {
    id: root

    readonly property bool enabled: Platform.isHyprland

    signal changed

    // Quickshell keeps names, focus and workspace membership current from
    // Hyprland's events, but the rest (position, size, floating, focus
    // history) only from a refresh: refresh after every burst of events.
    Timer {
        id: refreshTimer
        interval: 40
        onTriggered: {
            Hyprland.refreshMonitors();
            Hyprland.refreshWorkspaces();
            Hyprland.refreshToplevels();
        }
    }

    // One change for a burst of updates.
    Timer {
        id: changeTimer
        interval: 16
        onTriggered: root.changed()
    }

    function scheduleChange() {
        if (root.enabled)
            changeTimer.restart();
    }

    Connections {
        target: root.enabled ? Hyprland : null
        function onRawEvent(event) {
            refreshTimer.restart();
            root.scheduleChange();
        }
        function onFocusedMonitorChanged() { root.scheduleChange(); }
        function onFocusedWorkspaceChanged() { root.scheduleChange(); }
        function onActiveToplevelChanged() { root.scheduleChange(); }
    }

    Connections {
        target: root.enabled ? Hyprland.toplevels : null
        function onValuesChanged() { root.scheduleChange(); }
    }

    Connections {
        target: root.enabled ? Hyprland.workspaces : null
        function onValuesChanged() { root.scheduleChange(); }
    }

    Connections {
        target: root.enabled ? Hyprland.monitors : null
        function onValuesChanged() { root.scheduleChange(); }
    }

    // A refresh updates each object's lastIpcObject on its own.
    component ObjectWatcher: Connections {
        required property var modelData
        target: modelData
        ignoreUnknownSignals: true
        function onLastIpcObjectChanged() { root.scheduleChange(); }
        function onTitleChanged() { root.scheduleChange(); }
        function onActivatedChanged() { root.scheduleChange(); }
        function onWorkspaceChanged() { root.scheduleChange(); }
        function onActiveWorkspaceChanged() { root.scheduleChange(); }
        function onActiveChanged() { root.scheduleChange(); }
        function onFocusedChanged() { root.scheduleChange(); }
    }

    Instantiator {
        model: root.enabled ? Hyprland.toplevels : null
        delegate: ObjectWatcher {}
    }

    Instantiator {
        model: root.enabled ? Hyprland.workspaces : null
        delegate: ObjectWatcher {}
    }

    Instantiator {
        model: root.enabled ? Hyprland.monitors : null
        delegate: ObjectWatcher {}
    }

    function refresh() {
        if (root.enabled)
            refreshTimer.restart();
    }

    // ---- state ----

    // Window addresses as Hyprland's dispatchers take them: "0x...".
    function addressOf(toplevel) {
        const ipc = toplevel.lastIpcObject || {};
        const address = String(ipc.address || toplevel.address || "");
        return address === "" || address.startsWith("0x") ? address : "0x" + address;
    }

    // [x, y] from a pair in lastIpcObject: Qt hands lists over as
    // sequences, not JS arrays, so Array.isArray is false for them.
    function pair(value) {
        return value && value.length === 2 ? [Number(value[0]), Number(value[1])] : [0, 0];
    }

    function workspaceRef(ws) {
        return ws ? {id: ws.id, name: ws.name, identity: ws.name} : {id: 0, name: "", identity: ""};
    }

    function monitorState(mon) {
        const ipc = mon.lastIpcObject || {};
        const scale = mon.scale > 0 ? mon.scale : 1;
        const transform = Number(ipc.transform || 0);
        const rotated = transform % 2 === 1;
        return {
            id: mon.name,
            name: mon.name,
            focused: mon === Hyprland.focusedMonitor,
            width: mon.width,
            height: mon.height,
            logicalWidth: Math.round((rotated ? mon.height : mon.width) / scale),
            logicalHeight: Math.round((rotated ? mon.width : mon.height) / scale),
            refreshRate: Number(ipc.refreshRate || 60),
            scale: scale,
            x: mon.x,
            y: mon.y,
            transform: transform,
            overviewOpen: false,
            activeWorkspace: root.workspaceRef(mon.activeWorkspace),
            visibleWorkspace: root.workspaceRef(mon.activeWorkspace)
        };
    }

    // {clients, workspaces, monitors}, shaped like BerserkerctlService's
    // X11 mapping: "active" is the focused workspace, a monitor's
    // activeWorkspace the one it shows.
    function snapshot() {
        if (!root.enabled)
            return {clients: [], workspaces: [], monitors: []};

        const focusedMonitor = Hyprland.focusedMonitor;
        const focusedWorkspace = Hyprland.focusedWorkspace;
        const activeToplevel = Hyprland.activeToplevel;

        const monitorObjects = Hyprland.monitors.values;
        const monitors = monitorObjects.map(mon => root.monitorState(mon));

        // Workspaces on screen: each monitor's own, plus an open special one.
        const shown = {};
        for (const mon of monitorObjects) {
            if (mon.activeWorkspace)
                shown[mon.activeWorkspace.name] = true;
            const special = String((mon.lastIpcObject || {}).specialWorkspace?.name || "");
            if (special)
                shown[special] = true;
        }

        const workspaces = Hyprland.workspaces.values.map(ws => ({
            id: ws.id,
            name: ws.name,
            identity: ws.name,
            monitor: ws.monitor ? ws.monitor.name : "",
            active: ws === focusedWorkspace,
            layout: "",
            windows: ws.toplevels ? ws.toplevels.values.length : Number((ws.lastIpcObject || {}).windows || 0)
        }));

        const clients = Hyprland.toplevels.values.map(t => {
            const ipc = t.lastIpcObject || {};
            const hidden = Boolean(ipc.hidden);
            const ws = t.workspace;
            return {
                address: root.addressOf(t),
                class: String(ipc.class || t.wayland?.appId || ""),
                title: t.title || String(ipc.title || ""),
                workspace: root.workspaceRef(ws),
                monitor: t.monitor ? t.monitor.name : (focusedMonitor ? focusedMonitor.name : ""),
                floating: Boolean(ipc.floating),
                // An int (0 none, 1 maximised, 2 fullscreen) on current
                // Hyprland, a bool on old ones.
                fullscreen: Number(ipc.fullscreen || 0) > 0,
                hidden: hidden,
                visible: !hidden && ws !== null && shown[ws.name] === true,
                mapped: ipc.mapped !== false,
                at: root.pair(ipc.at),
                size: root.pair(ipc.size),
                xwayland: Boolean(ipc.xwayland),
                // Quickshell learns the active window from Hyprland's
                // activewindow event, so it's null until focus first
                // moves; until then Hyprland's own focus history says.
                is_focused: activeToplevel ? t === activeToplevel : (ipc.focusHistoryID === 0 && ws === focusedWorkspace),
                focusHistoryID: ipc.focusHistoryID ?? 999999
            };
        });

        return {clients: clients, workspaces: workspaces, monitors: monitors};
    }

    // ---- actions ----

    // Runs one of the classic dispatcher strings the UI sends
    // ("workspace 3", "focuswindow address:0x..."). Hyprland with a Lua
    // config takes only hl.dsp.* calls, so translate for it.
    function dispatch(command) {
        const c = String(command || "").trim();
        if (!root.enabled || c === "")
            return;
        const space = c.indexOf(" ");
        const action = space < 0 ? c : c.substring(0, space);
        const args = space < 0 ? "" : c.substring(space + 1).trim();

        if (action === "exec") {
            Quickshell.execDetached(["sh", "-c", args]);
            return;
        }
        // Hyprland has no overview of its own; the shell's is used.
        if (action === "overview")
            return;
        if (!Hyprland.usingLua) {
            Hyprland.dispatch(c);
            return;
        }
        const lua = root.luaFor(action, args);
        if (lua)
            Hyprland.dispatch(lua);
        else
            console.warn("HyprlandWm: no Lua form for dispatcher:", c);
    }

    function luaString(value) {
        return JSON.stringify(String(value));
    }

    // "address:0x..." from a dispatcher argument, or "".
    function windowTarget(args) {
        const m = String(args).match(/address:([^\s,]+)/);
        return m ? "address:" + m[1] : "";
    }

    function windowField(args) {
        const target = root.windowTarget(args);
        return target ? ", window = " + root.luaString(target) : "";
    }

    // "exact 50% 30%, address:0x..." to global layout pixels. Percentages
    // are of the window's monitor, as in the classic dispatcher.
    function pixelMove(args) {
        const m = String(args).match(/^exact\s+(-?[\d.]+)(%?)\s+(-?[\d.]+)(%?)/);
        if (!m)
            return "";
        const address = root.windowTarget(args).replace(/^address:/, "");
        const toplevel = Hyprland.toplevels.values.find(t => root.addressOf(t) === address);
        const mon = toplevel && toplevel.monitor ? root.monitorState(toplevel.monitor) : null;
        const axis = (value, percent, origin, size) => {
            const v = parseFloat(value);
            return Math.round(percent && mon ? origin + v * size / 100 : v);
        };
        const x = axis(m[1], m[2] === "%", mon ? mon.x : 0, mon ? mon.logicalWidth : 0);
        const y = axis(m[3], m[4] === "%", mon ? mon.y : 0, mon ? mon.logicalHeight : 0);
        return "hl.dsp.window.move({ x = " + x + ", y = " + y + root.windowField(args) + " })";
    }

    function luaFor(action, args) {
        switch (action) {
        case "workspace":
            return "hl.dsp.focus({ workspace = " + root.luaString(args) + " })";
        case "focuswindow":
            return "hl.dsp.focus({ window = " + root.luaString(root.windowTarget(args) || args) + " })";
        case "closewindow": {
            const target = root.windowTarget(args);
            return target ? "hl.dsp.window.close({ window = " + root.luaString(target) + " })" : "hl.dsp.window.close()";
        }
        case "movetoworkspace":
        case "movetoworkspacesilent": {
            const comma = args.indexOf(",");
            const workspace = (comma < 0 ? args : args.substring(0, comma)).trim();
            const follow = action === "movetoworkspacesilent" ? ", follow = false" : "";
            return "hl.dsp.window.move({ workspace = " + root.luaString(workspace) + follow + root.windowField(args) + " })";
        }
        case "movewindowpixel":
            return root.pixelMove(args);
        case "focusmonitor":
            return "hl.dsp.focus({ monitor = " + root.luaString(args) + " })";
        case "togglespecialworkspace":
            return args ? "hl.dsp.workspace.toggle_special(" + root.luaString(args) + ")" : "hl.dsp.workspace.toggle_special()";
        case "fullscreen":
            // Classic "fullscreen 1" is the maximise toggle.
            return 'hl.dsp.window.fullscreen({ mode = "' + (args.startsWith("1") ? "maximized" : "fullscreen") + '", action = "toggle" })';
        case "exit":
            return "hl.dsp.exit()";
        }
        return "";
    }
}
