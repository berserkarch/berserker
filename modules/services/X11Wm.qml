pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.globals

// Window manager state for X11, read from the EWMH root-window hints any
// standards-compliant window manager publishes (i3, bspwm, openbox, xfwm4,
// fluxbox, ...). Changes arrive through `xprop -spy`; actions go through
// xdotool, or i3-msg when the window manager is i3.
Singleton {
    id: root

    readonly property bool enabled: Platform.isX11

    property string wmName: ""
    readonly property bool isI3: root.wmName.toLowerCase() === "i3"
    readonly property bool isXfwm: root.wmName.toLowerCase().startsWith("xfwm")

    property int currentDesktop: -1
    // [{ index, name, number, viewport: [x, y] }]
    property var desktops: []
    // [{ id, desktop, cls, instance, title, fullscreen, hidden, x, y,
    //    width, height, viewable }]
    property var windows: []
    property string activeWindow: ""
    property string activeTitle: ""

    // Window ids, most recently focused first.
    property var focusOrder: []

    signal changed

    // ---- parsing helpers ----

    // `PROP = "a", "b"` -> ["a", "b"]
    function parseStrings(value) {
        const result = [];
        const re = /"((?:[^"\\]|\\.)*)"/g;
        let m;
        while ((m = re.exec(value)) !== null)
            result.push(m[1].replace(/\\(.)/g, "$1"));
        return result;
    }

    function parseNumbers(value) {
        return value.split(",").map(v => parseInt(v.trim())).filter(v => !isNaN(v));
    }

    function parseWindowIds(value) {
        const hash = value.indexOf("#");
        if (hash < 0)
            return [];
        return value.slice(hash + 1).split(",").map(v => v.trim()).filter(v => v.startsWith("0x"));
    }

    // Splits xprop -notype output into { PROP: rawValue }.
    function parseProps(text) {
        const props = {};
        for (const line of text.split("\n")) {
            const m = line.match(/^([A-Z_0-9]+)(?:\(\w+\))?\s*(?:=|:)\s*(.*)$/);
            if (m)
                props[m[1]] = m[2];
        }
        return props;
    }

    function normalizeId(id) {
        const n = parseInt(String(id), 16);
        return isNaN(n) ? String(id) : "0x" + n.toString(16);
    }

    function desktopNumber(name, index) {
        const n = parseInt(name);
        return isNaN(n) ? index + 1 : n;
    }

    // ---- refresh ----

    readonly property string rootProps: "_NET_CURRENT_DESKTOP _NET_NUMBER_OF_DESKTOPS _NET_DESKTOP_NAMES _NET_DESKTOP_VIEWPORT _NET_ACTIVE_WINDOW _NET_CLIENT_LIST"

    // One process prints the root hints, then each client's hints after an
    // "@ <id>" marker line.
    readonly property string refreshScript: 'xprop -root -notype ' + root.rootProps + '; '
        + 'for w in $(xprop -root -notype _NET_CLIENT_LIST | sed "s/.*# //; s/,//g"); do '
        + 'case "$w" in 0x*) echo "@ $w"; xprop -id "$w" -notype _NET_WM_DESKTOP WM_CLASS _NET_WM_NAME WM_NAME _NET_WM_STATE 2>/dev/null; '
        + 'xwininfo -id "$w" 2>/dev/null | grep -E "Absolute upper-left|^  Width|^  Height|Map State";; esac; done'

    Process {
        id: refreshProc
        command: ["sh", "-c", root.refreshScript]
        stdout: StdioCollector {
            id: refreshOut
            onStreamFinished: root.applyRefresh(refreshOut.text)
        }
    }

    function refresh() {
        if (!root.enabled)
            return;
        if (refreshProc.running) {
            refreshAgain.pending = true;
            return;
        }
        refreshProc.running = true;
    }

    // A change during a refresh needs another pass once it finishes.
    QtObject {
        id: refreshAgain
        property bool pending: false
    }

    Connections {
        target: refreshProc
        function onRunningChanged() {
            if (!refreshProc.running && refreshAgain.pending) {
                refreshAgain.pending = false;
                refreshDebounce.restart();
            }
        }
    }

    Timer {
        id: refreshDebounce
        interval: 40
        onTriggered: root.refresh()
    }

    function applyRefresh(text) {
        const sections = text.split(/^@ /m);
        const rootProps = root.parseProps(sections[0] || "");

        const names = root.parseStrings(rootProps._NET_DESKTOP_NAMES || "");
        const count = parseInt(rootProps._NET_NUMBER_OF_DESKTOPS) || names.length;
        const viewports = root.parseNumbers(rootProps._NET_DESKTOP_VIEWPORT || "");
        const desktops = [];
        for (let i = 0; i < count; i++) {
            const name = names[i] !== undefined ? names[i] : String(i + 1);
            desktops.push({
                index: i,
                name: name,
                number: root.desktopNumber(name, i),
                viewport: [viewports[i * 2] || 0, viewports[i * 2 + 1] || 0]
            });
        }

        const windows = [];
        for (let s = 1; s < sections.length; s++) {
            const section = sections[s];
            const nl = section.indexOf("\n");
            const id = root.normalizeId(section.slice(0, nl < 0 ? undefined : nl).trim());
            const props = root.parseProps(nl < 0 ? "" : section.slice(nl + 1));
            const cls = root.parseStrings(props.WM_CLASS || "");
            const title = root.parseStrings(props._NET_WM_NAME || "")[0] ?? root.parseStrings(props.WM_NAME || "")[0] ?? "";
            const state = props._NET_WM_STATE || "";
            const desktop = parseInt(props._NET_WM_DESKTOP);
            const geo = key => {
                const m = section.match(new RegExp(key + ":\\s*(-?\\d+)"));
                return m ? parseInt(m[1]) : 0;
            };
            windows.push({
                x: geo("Absolute upper-left X"),
                y: geo("Absolute upper-left Y"),
                width: geo("Width"),
                height: geo("Height"),
                viewable: section.indexOf("IsViewable") !== -1,
                id: id,
                desktop: isNaN(desktop) ? -1 : desktop,
                instance: cls[0] || "",
                cls: cls[1] || cls[0] || "",
                title: title,
                fullscreen: state.indexOf("_NET_WM_STATE_FULLSCREEN") !== -1,
                hidden: state.indexOf("_NET_WM_STATE_HIDDEN") !== -1
            });
        }

        const activeIds = root.parseWindowIds(rootProps._NET_ACTIVE_WINDOW || "");
        const active = activeIds.length > 0 && activeIds[0] !== "0x0" ? root.normalizeId(activeIds[0]) : "";

        root.desktops = desktops;
        root.windows = windows;
        root.currentDesktop = parseInt(rootProps._NET_CURRENT_DESKTOP);
        if (isNaN(root.currentDesktop))
            root.currentDesktop = -1;
        root.setActiveWindow(active);
        root.changed();
    }

    function setActiveWindow(id) {
        if (id !== "") {
            const order = root.focusOrder.filter(w => w !== id);
            order.unshift(id);
            root.focusOrder = order;
        }
        if (id === root.activeWindow) {
            const win = root.windows.find(w => w.id === id);
            if (win && win.title !== root.activeTitle)
                root.activeTitle = win.title;
            return;
        }
        root.activeWindow = id;
        const win = root.windows.find(w => w.id === id);
        root.activeTitle = win ? win.title : "";
    }

    // ---- watchers ----

    // Root-window hint changes (workspaces, client list, focus).
    Process {
        id: rootSpy
        command: ["xprop", "-root", "-spy", "-notype"].concat(root.rootProps.split(" "))
        running: root.enabled
        stdout: SplitParser {
            onRead: _ => refreshDebounce.restart()
        }
        onExited: if (root.enabled) respawn.restart()
    }

    Timer {
        id: respawn
        interval: 1000
        onTriggered: rootSpy.running = true
    }

    // Title changes of the focused window.
    Process {
        id: titleSpy
        command: root.activeWindow !== "" ? ["xprop", "-id", root.activeWindow, "-spy", "-notype", "_NET_WM_NAME"] : ["true"]
        running: root.enabled && root.activeWindow !== ""
        stdout: SplitParser {
            onRead: line => {
                const title = root.parseStrings(line)[0];
                if (title === undefined)
                    return;
                root.activeTitle = title;
                const wins = root.windows.slice();
                const win = wins.find(w => w.id === root.activeWindow);
                if (win && win.title !== title) {
                    win.title = title;
                    root.windows = wins;
                    root.changed();
                }
            }
        }
    }

    onActiveWindowChanged: {
        // Restart the title watcher on the new window.
        titleSpy.running = false;
        if (root.enabled && root.activeWindow !== "")
            titleSpy.running = true;
    }

    Process {
        id: wmNameProc
        command: ["sh", "-c", 'c=$(xprop -root -notype _NET_SUPPORTING_WM_CHECK | sed "s/.*# //"); xprop -id "$c" -notype _NET_WM_NAME 2>/dev/null']
        stdout: StdioCollector {
            id: wmNameOut
            onStreamFinished: root.wmName = root.parseStrings(wmNameOut.text)[0] || ""
        }
    }

    Component.onCompleted: {
        if (!root.enabled)
            return;
        wmNameProc.running = true;
        root.refresh();
    }

    // ---- actions ----

    function exec(argv) {
        Quickshell.execDetached(argv);
    }

    function i3(command) {
        root.exec(["i3-msg", "-q", command]);
    }

    function desktopFor(ref) {
        const value = String(ref).trim();
        return root.desktops.find(d => d.name === value)
            || root.desktops.find(d => String(d.number) === value)
            || null;
    }

    // ref: workspace number or name, or relative "r+1"/"e-1"/"+1"/"-1",
    // or "previous".
    function switchWorkspace(ref) {
        const value = String(ref).trim();
        const rel = value.match(/^[re]?([+-]\d+)$/);
        if (rel) {
            const step = parseInt(rel[1]);
            if (root.isI3) {
                root.i3(step > 0 ? "workspace next_on_output" : "workspace prev_on_output");
                return;
            }
            const n = root.desktops.length;
            if (n === 0)
                return;
            const target = ((root.currentDesktop + step) % n + n) % n;
            root.exec(["xdotool", "set_desktop", String(target)]);
            return;
        }
        if (value === "previous") {
            if (root.isI3)
                root.i3("workspace back_and_forth");
            return;
        }
        if (root.isI3) {
            // i3 creates workspaces on demand, so switch by number or name.
            root.i3(/^\d+$/.test(value) ? "workspace number " + value : "workspace \"" + value.replace(/"/g, '\\"') + "\"");
            return;
        }
        const desktop = root.desktopFor(value);
        if (desktop)
            root.exec(["xdotool", "set_desktop", String(desktop.index)]);
    }

    function focusWindow(id) {
        if (root.isI3)
            root.i3("[id=\"" + parseInt(id, 16) + "\"] focus");
        else
            root.exec(["xdotool", "windowactivate", String(id)]);
    }

    function closeWindow(id) {
        const target = id || root.activeWindow;
        if (!target)
            return;
        if (root.isI3)
            root.i3("[id=\"" + parseInt(target, 16) + "\"] kill");
        else
            // Prefer the polite _NET_CLOSE_WINDOW request when wmctrl exists.
            root.exec(["sh", "-c", 'command -v wmctrl >/dev/null && exec wmctrl -ic "$1"; exec xdotool windowclose "$1"', "sh", String(target)]);
    }

    function moveWindowToWorkspace(ref, id) {
        const target = id || root.activeWindow;
        if (!target)
            return;
        const value = String(ref).trim();
        if (root.isI3) {
            const ws = /^\d+$/.test(value) ? "number " + value : "\"" + value.replace(/"/g, '\\"') + "\"";
            root.i3("[id=\"" + parseInt(target, 16) + "\"] move container to workspace " + ws);
            return;
        }
        const desktop = root.desktopFor(value);
        if (desktop)
            root.exec(["xdotool", "set_desktop_for_window", String(target), String(desktop.index)]);
    }

    function setFullscreen(on) {
        if (root.isI3)
            root.i3(on ? "fullscreen enable" : "fullscreen disable");
        else
            root.exec(["sh", "-c", 'command -v wmctrl >/dev/null && wmctrl -r :ACTIVE: -b ' + (on ? "add" : "remove") + ',fullscreen']);
    }
}
