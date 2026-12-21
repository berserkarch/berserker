pragma Singleton

import QtQuick
import Quickshell
import qs.modules.globals

Singleton {
    id: root

    property var focusedMonitor: null
    property var focusedWorkspace: null
    property var focusedClient: null

    // Window manager state for the shell: X11Wm on X11, HyprlandWm on
    // Hyprland, both mapped to the same clients / workspaces / monitors.

    // Neither i3 nor Hyprland has an overview of its own: the shell's
    // overview is used.
    property bool overviewOpen: false
    readonly property bool nativeOverviewSupported: false

    // "hyprland", or the X11 window manager's name ("i3", ...).
    property string compositorName: ""

    // How many workspaces exist when the window manager has a fixed set
    // (xfwm4 and other EWMH window managers: _NET_NUMBER_OF_DESKTOPS), or
    // 0 when it makes them on demand (i3, Hyprland). The bar shows no more
    // workspaces than this, since switching to a missing one does nothing.
    readonly property int fixedWorkspaceCount: Platform.isX11 && X11Wm.wmName !== "" && !X11Wm.isI3 ? X11Wm.desktops.length : 0
    function workspacesShown(configured) {
        return root.fixedWorkspaceCount > 0 ? Math.min(configured, root.fixedWorkspaceCount) : configured;
    }

    property int focusHistoryCounter: 0

    property QtObject clients: QtObject {
        property var values: []
    }

    property QtObject monitors: QtObject {
        property var values: []
    }

    property QtObject workspaces: QtObject {
        property var values: []
    }

    signal rawEvent(var event)

    function workspaceName(value) {
        const name = String(value ?? "");
        if (name.startsWith("special:")) return name;
        const separator = name.lastIndexOf(":");
        return separator >= 0 ? name.slice(separator + 1) : name;
    }

    function workspaceRef(value) {
        const identity = String(value ?? "");
        const name = root.workspaceName(identity);
        const numericId = Number(name);
        return {
            id: Number.isFinite(numericId) ? numericId : (parseInt(name) || 0),
            name: name,
            identity: identity
        };
    }

    function dispatch(command) {
        if (!command) return;
        if (Platform.isX11) {
            root.dispatchX11(command);
            return;
        }
        HyprlandWm.dispatch(command);
    }

    // ---- X11 (EWMH window managers, via X11Wm) ----

    function dispatchX11(command) {
        const spaceIdx = command.indexOf(' ');
        const action = spaceIdx !== -1 ? command.substring(0, spaceIdx).trim() : command.trim();
        const rawArgs = spaceIdx !== -1 ? command.substring(spaceIdx + 1).trim() : "";
        const getAddr = str => {
            const m = str.match(/address:([^\s,]+)/);
            return m ? m[1] : str.trim();
        };

        switch (action) {
        case "workspace":
            X11Wm.switchWorkspace(rawArgs);
            break;
        case "focuswindow":
            X11Wm.focusWindow(getAddr(rawArgs));
            break;
        case "closewindow":
            X11Wm.closeWindow(getAddr(rawArgs));
            break;
        case "movetoworkspacesilent": {
            const parts = rawArgs.split(',');
            X11Wm.moveWindowToWorkspace(parts[0].trim(), parts.length > 1 ? getAddr(parts[1]) : "");
            break;
        }
        case "fullscreen":
            X11Wm.setFullscreen(rawArgs.startsWith("1"));
            break;
        case "focusmonitor":
            if (X11Wm.isI3)
                X11Wm.i3("focus output \"" + rawArgs + "\"");
            break;
        case "togglespecialworkspace":
            if (X11Wm.isI3)
                X11Wm.i3("scratchpad show");
            break;
        case "exec":
            Quickshell.execDetached(["sh", "-c", rawArgs]);
            break;
        default:
            // Hyprland-only actions (overview, movewindowpixel, ...) have
            // no generic X11 equivalent.
            break;
        }
    }

    // Visible workspace per monitor, remembered while it was focused:
    // EWMH only reports the focused one.
    property var x11VisibleByMonitor: ({})

    function applyX11State() {
        const screens = Quickshell.screens || [];
        const mons = [];
        for (let i = 0; i < screens.length; i++) {
            const s = screens[i];
            mons.push({name: s.name, x: s.x, y: s.y, width: s.width, height: s.height});
        }
        const monitorAt = (x, y) => mons.find(m => x >= m.x && x < m.x + m.width && y >= m.y && y < m.y + m.height) || mons[0] || null;

        const current = X11Wm.currentDesktop;
        const windowCounts = {};
        for (const w of X11Wm.windows)
            windowCounts[w.desktop] = (windowCounts[w.desktop] || 0) + 1;

        const mappedWorkspaces = X11Wm.desktops.map(d => {
            const mon = monitorAt(d.viewport[0], d.viewport[1]);
            return {
                id: d.number,
                name: d.name,
                identity: d.name,
                monitor: mon ? mon.name : "",
                active: d.index === current,
                layout: "",
                windows: windowCounts[d.index] || 0,
                index: d.index
            };
        });
        const focusedWs = mappedWorkspaces.find(ws => ws.active) || null;
        const ref = ws => ws ? {id: ws.id, name: ws.name, identity: ws.identity} : {id: 0, name: "", identity: ""};

        if (focusedWs && focusedWs.monitor) {
            const visible = Object.assign({}, root.x11VisibleByMonitor);
            visible[focusedWs.monitor] = focusedWs.name;
            root.x11VisibleByMonitor = visible;
        }

        const focusedMonitorName = focusedWs ? focusedWs.monitor : (mons[0] ? mons[0].name : "");
        const mappedMonitors = mons.map(m => {
            const onMonitor = mappedWorkspaces.filter(ws => ws.monitor === m.name);
            const remembered = onMonitor.find(ws => ws.name === root.x11VisibleByMonitor[m.name]);
            const visibleWs = m.name === focusedMonitorName ? focusedWs : (remembered || onMonitor[0] || null);
            return {
                id: m.name,
                name: m.name,
                focused: m.name === focusedMonitorName,
                width: m.width,
                height: m.height,
                logicalWidth: m.width,
                logicalHeight: m.height,
                refreshRate: 60,
                scale: 1,
                x: m.x,
                y: m.y,
                transform: 0,
                overviewOpen: false,
                activeWorkspace: ref(visibleWs),
                visibleWorkspace: ref(visibleWs)
            };
        });
        const visibleNames = mappedMonitors.map(m => m.visibleWorkspace.name);

        const order = X11Wm.focusOrder;
        const mappedClients = X11Wm.windows.map(w => {
            const ws = mappedWorkspaces.find(x => x.index === w.desktop);
            const rank = order.indexOf(w.id);
            return {
                address: w.id,
                class: w.cls,
                title: w.title,
                workspace: ref(ws),
                monitor: ws ? ws.monitor : focusedMonitorName,
                floating: false,
                fullscreen: w.fullscreen,
                hidden: w.hidden,
                visible: w.viewable && (ws ? visibleNames.indexOf(ws.name) !== -1 : true),
                mapped: true,
                at: [w.x, w.y],
                size: [w.width, w.height],
                xwayland: false,
                is_focused: w.id === X11Wm.activeWindow,
                focusHistoryID: rank < 0 ? 999999 : rank
            };
        });

        root.publishState(mappedClients, mappedWorkspaces, mappedMonitors);
    }

    // ---- Hyprland (via HyprlandWm, on Quickshell.Hyprland) ----

    function applyHyprlandState() {
        const state = HyprlandWm.snapshot();
        root.publishState(state.clients, state.workspaces, state.monitors);
    }

    // Sets the state from the standalone (X11, Hyprland) mappings.
    function publishState(mappedClients, mappedWorkspaces, mappedMonitors) {
        root.clients.values = mappedClients;
        root.workspaces.values = mappedWorkspaces;
        root.monitors.values = mappedMonitors;
        const focusedWs = mappedWorkspaces.find(ws => ws.active) || null;
        const focusedClient = mappedClients.find(c => c.is_focused) || null;
        if (focusedClient !== root.focusedClient) root.focusedClient = focusedClient;
        if (focusedWs !== root.focusedWorkspace) root.focusedWorkspace = focusedWs;
        const focusedMonitor = mappedMonitors.find(m => m.focused) || null;
        if (focusedMonitor !== root.focusedMonitor) root.focusedMonitor = focusedMonitor;
        root.rawEvent({service: "compositor", method: "state", data: null});
    }

    Connections {
        target: Platform.isX11 ? X11Wm : null
        function onChanged() { root.applyX11State(); }
        function onWmNameChanged() { root.compositorName = X11Wm.wmName.toLowerCase() || "x11"; }
    }

    Connections {
        target: Platform.isX11 ? Quickshell : null
        function onScreensChanged() { root.applyX11State(); }
    }

    Connections {
        target: Platform.isHyprland ? HyprlandWm : null
        function onChanged() { root.applyHyprlandState(); }
    }

    function monitorFor(screen) {
        if (!screen) return null;
        const screenName = screen.name || screen;
        const values = root.monitors.values || [];
        for (let i = 0; i < values.length; i++) {
            if (values[i].name === screenName) return values[i];
        }
        return null;
    }

    Component.onCompleted: {
        if (Platform.isX11) {
            root.compositorName = X11Wm.wmName.toLowerCase() || "x11";
            root.applyX11State();
        } else if (Platform.isHyprland) {
            root.compositorName = "hyprland";
            root.applyHyprlandState();
        }
    }
}
