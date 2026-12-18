pragma Singleton

import QtQuick
import Quickshell
import qs.modules.globals

Singleton {
    id: root

    property var focusedMonitor: null
    property var focusedWorkspace: null
    property var focusedClient: null

    // Compositor-level overview state from `overview_open` in the state dump.
    property bool overviewOpen: false

    readonly property bool nativeOverviewSupported: compositorName === "niri" || compositorName === "mango"

    // Compositor backend name ("hyprland"/"niri"/"mango"), from
    // `berserkerctl system get-compositor`. Empty until the daemon + berserkerctl
    // daemon are up; probed with retries below.
    property string compositorName: ""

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
        if (Platform.isHyprland) {
            HyprlandWm.dispatch(command);
            return;
        }

        const spaceIdx = command.indexOf(' ');
        const action = spaceIdx !== -1 ? command.substring(0, spaceIdx).trim() : command.trim();
        const rawArgs = spaceIdx !== -1 ? command.substring(spaceIdx + 1).trim() : "";

        const getAddr = (str) => {
            const m = str.match(/address:([^\s,]+)/);
            return m ? m[1] : str.trim();
        };

        let cmdArgs = [];

        if (action === "workspace") {
            cmdArgs = ["workspace", "switch", rawArgs];
        } else if (action === "closewindow") {
            cmdArgs = ["window", "close", getAddr(rawArgs)];
        } else if (action === "focuswindow") {
            cmdArgs = ["window", "focus", getAddr(rawArgs)];
        } else if (action === "movetoworkspacesilent") {
            const subParts = rawArgs.split(',');
            cmdArgs = ["window", "move-to-workspace-silent", subParts[0].trim()];
            if (subParts.length > 1) {
                cmdArgs.push(getAddr(subParts[1]));
            }
        } else if (action === "focusmonitor") {
            cmdArgs = ["monitor", "focus", rawArgs];
        } else if (action === "togglespecialworkspace") {
            cmdArgs = ["workspace", "toggle-special"];
            if (rawArgs) cmdArgs.push(rawArgs);
        } else if (action === "overview") {
            cmdArgs = ["overview", "toggle"];
        } else if (action === "fullscreen") {
            const state = rawArgs.trim().startsWith("1") ? "1" : "0";
            cmdArgs = ["window", "fullscreen", state];
        } else {
            cmdArgs = ["system", "execute", command];
        }

        BackendService.notify("compositor.dispatch", {args: cmdArgs.filter(x => x !== "" && x !== undefined)});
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

    function applyState(state) {
        if (!state) return;

        if (state.overview_open !== undefined && state.overview_open !== null) {
            root.overviewOpen = state.overview_open;
        }

        if (state.windows) {
            const existingClients = root.clients.values || [];
            const workspaceStates = state.workspaces || [];
            const mappedClients = state.windows.map(win => {
                const metadata = win.metadata || {};
                const rawWorkspaceId = String(win.workspace_id || "");
                const workspaceState = workspaceStates.find(ws =>
                    String(ws.id ?? "") === rawWorkspaceId || String(ws.name ?? "") === rawWorkspaceId
                );
                const workspaceName = root.workspaceName(workspaceState ? (workspaceState.name || workspaceState.id) : rawWorkspaceId);
                const parsedWorkspaceId = Number(workspaceName);
                const workspaceId = Number.isFinite(parsedWorkspaceId) ? parsedWorkspaceId : (parseInt(workspaceName) || 0);
                const monitorId = String(metadata.monitor_id ?? metadata.monitor ?? "");
                const existing = existingClients.find(c => c.address === win.id);
                const prevFocus = existing && existing.focusHistoryID !== undefined ? existing.focusHistoryID : 999999;
                const newFocus = win.is_focused ? (existing && existing.is_focused ? prevFocus : --root.focusHistoryCounter) : prevFocus;
                return {
                    address: win.id,
                    class: win.app_id,
                    title: win.title,
                    workspace: { id: workspaceId, name: workspaceName, identity: rawWorkspaceId },
                    monitor: monitorId,
                    floating: win.is_floating,
                    fullscreen: win.is_fullscreen,
                    hidden: win.is_hidden,
                    visible: metadata.is_visible === undefined ? undefined : Boolean(metadata.is_visible),
                    mapped: true,
                    at: [metadata.x || 0, metadata.y || 0],
                    size: [metadata.width || 0, metadata.height || 0],
                    xwayland: metadata.xwayland || false,
                    is_focused: win.is_focused || false,
                    focusHistoryID: newFocus
                };
            });
            root.clients.values = mappedClients;
            const focused = mappedClients.find(w => w.address === (root.focusedClient ? root.focusedClient.address : undefined)) || mappedClients.find(w => w.is_focused) || null;
            if (focused !== root.focusedClient) {
                root.focusedClient = focused;
            }
        }

        if (state.workspaces) {
            const mappedWorkspaces = state.workspaces.map(ws => {
                const metadata = ws.metadata || {};
                const identity = String(ws.id ?? ws.name ?? "");
                const name = root.workspaceName(String(ws.name || ws.id || ""));
                const parsedIndex = Number(metadata.index ?? name);
                const id = Number.isFinite(parsedIndex) ? parsedIndex : (parseInt(name) || 0);
                return {
                    id: id,
                    name: name || String(id),
                    identity: identity,
                    monitor: String(ws.monitor_id ?? metadata.monitor_id ?? ""),
                    active: ws.is_active,
                    layout: String(metadata.layout ?? ""),
                    windows: 0
                };
            });
            root.workspaces.values = mappedWorkspaces;
            const focusedMonitorState = (state.monitors || []).find(mon => mon.is_focused);
            const focusedMonitorId = focusedMonitorState ? String(focusedMonitorState.id ?? focusedMonitorState.name ?? "") : "";
            const focusedMonitorName = focusedMonitorState ? String(focusedMonitorState.name ?? "") : "";
            const focused = mappedWorkspaces.find(ws => ws.active && (!focusedMonitorId || ws.monitor === focusedMonitorId || ws.monitor === focusedMonitorName))
                || mappedWorkspaces.find(ws => ws.active)
                || null;
            if (focused !== root.focusedWorkspace) {
                root.focusedWorkspace = focused;
            }
        }

        if (state.monitors) {
            const mappedWorkspaces = root.workspaces.values || [];
            const mappedMonitors = state.monitors.map(mon => {
                const metadata = mon.metadata || {};
                const id = String(mon.id ?? mon.name ?? "");
                const name = String(mon.name ?? id);
                const workspaceOnMonitor = ws => ws.monitor === id || ws.monitor === name;
                const findWorkspace = value => {
                    const identity = String(value ?? "");
                    if (!identity) return null;
                    const name = root.workspaceName(identity);
                    return mappedWorkspaces.find(ws =>
                        workspaceOnMonitor(ws) && (ws.identity === identity || ws.name === identity || ws.name === name || String(ws.id) === identity)
                    );
                };
                const activeWorkspace = findWorkspace(metadata.active_workspace)
                    || mappedWorkspaces.find(ws => workspaceOnMonitor(ws) && ws.active)
                    || (metadata.active_workspace !== undefined && metadata.active_workspace !== null && String(metadata.active_workspace) !== ""
                        ? root.workspaceRef(metadata.active_workspace)
                        : null);
                const visibleWorkspace = findWorkspace(metadata.visible_workspace)
                    || (metadata.visible_workspace !== undefined && metadata.visible_workspace !== null && String(metadata.visible_workspace) !== ""
                        ? root.workspaceRef(metadata.visible_workspace)
                        : activeWorkspace);
                return {
                    id: id,
                    name: name,
                    focused: mon.is_focused,
                    width: mon.width,
                    height: mon.height,
                    logicalWidth: mon.logical_width || 0,
                    logicalHeight: mon.logical_height || 0,
                    refreshRate: mon.refresh_rate,
                    scale: mon.scale,
                    x: metadata.x || 0,
                    y: metadata.y || 0,
                    transform: Number(metadata.transform ?? 0),
                    overviewOpen: metadata.overview_open === undefined
                        ? Array.isArray(metadata.active_tags) && metadata.active_tags.some(tag => Number(tag) === 0)
                        : Boolean(metadata.overview_open),
                    activeWorkspace: activeWorkspace
                        ? { id: activeWorkspace.id, name: activeWorkspace.name, identity: activeWorkspace.identity }
                        : { id: 0, name: "", identity: "" },
                    visibleWorkspace: visibleWorkspace
                        ? { id: visibleWorkspace.id, name: visibleWorkspace.name, identity: visibleWorkspace.identity }
                        : { id: 0, name: "", identity: "" }
                };
            });
            root.monitors.values = mappedMonitors;
            const focused = mappedMonitors.find(mon => mon.focused) || null;
            if (focused !== root.focusedMonitor) {
                root.focusedMonitor = focused;
            }
        }
    }

    // Subscribe to the compositor service owned by the Go daemon. State
    // events arrive as raw {windows, workspaces, monitors} payloads; the
    // subscription auto-reconnects via BackendService when the daemon
    // restarts (e.g. after `berserker reload`). An explicit state call also
    // runs first so the initial snapshot is captured even if the daemon
    // emitted events before the subscription was wired up.
    property var compositorSub: null

    Timer {
        id: compositorNameProbe
        interval: 1000
        repeat: true
        property int attempts: 0

        onTriggered: {
            attempts++;
            if (attempts > 30) {
                running = false;
                return;
            }
            root.probeCompositorName();
        }
    }

    onCompositorNameChanged: {
        if (compositorName !== "") {
            compositorNameProbe.running = false;
        }
    }

    function probeCompositorName() {
        BackendService.call("compositor.dispatch", {args: ["system", "get-compositor"]}, (result, error) => {
            if (error || !result || result.error || result.exit_code !== 0) return;
            const name = (result.stdout || "").trim().toLowerCase();
            if (!name) return;
            Qt.callLater(() => {
                root.compositorName = name;
                compositorNameProbe.running = false;
            });
        });
    }

    Component.onCompleted: {
        if (Platform.isX11) {
            root.compositorName = X11Wm.wmName.toLowerCase() || "x11";
            root.applyX11State();
            return;
        }
        if (Platform.isHyprland) {
            root.compositorName = "hyprland";
            root.applyHyprlandState();
            return;
        }
        if (typeof BackendService.call === "function") {
            BackendService.call("compositor.state", {}, (result, error) => {
                if (result && !error) applyState(result);
            });
        }
        // Fire the first probe immediately; the timer only handles retries.
        probeCompositorName();
        compositorNameProbe.running = true;
        compositorSub = BackendService.addSubscription(["compositor"], (service, data) => {
            if (service !== "compositor.state" || !data) return;
            applyState(data);
            const ev = {
                service: "compositor",
                method: "state",
                data: data
            };
            root.rawEvent(ev);
        });
    }

    Component.onDestruction: {
        if (compositorSub !== null) {
            BackendService.removeSubscription(compositorSub);
        }
    }
}
