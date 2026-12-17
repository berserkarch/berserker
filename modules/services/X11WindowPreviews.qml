pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.modules.globals

// Static window previews for the overview on X11, where Wayland's live
// window capture (ScreencopyView) doesn't exist.
//
// One maim grab of the whole screen is cropped per window: each window
// that is on screen at grab time gets the shot plus its rectangle in it.
// Grabs happen right before the overview opens (so the overview doesn't
// cover the windows) and shortly after every workspace switch, so windows
// on hidden workspaces keep the image from when they were last on screen.
Singleton {
    id: root

    readonly property bool enabled: Platform.isX11 && (Config.performance?.windowPreview ?? true)
    readonly property string dir: Platform.cacheHome + "/berserker/x11-window-previews"

    // window id -> { source: "file://…", rect: Qt.rect(x, y, w, h) }
    property var previews: ({})

    property bool capturing: false
    property var pendingCallbacks: []
    property var captureWindows: []
    property string capturePath: ""

    function previewFor(id) {
        return root.previews[String(id ?? "")] ?? null;
    }

    // Grabs the screen, then calls `callback` (also when grabbing is off or
    // fails, so the caller is never left waiting).
    function capture(callback) {
        if (callback)
            root.pendingCallbacks.push(callback);
        if (!root.enabled || GlobalStates.lockscreenVisible) {
            root.flushCallbacks();
            return;
        }
        if (root.capturing)
            return;

        // Windows i3 shows right now: mapped and not minimised
        root.captureWindows = X11Wm.windows.filter(w => w.viewable && !w.hidden && w.width > 0 && w.height > 0);
        if (root.captureWindows.length === 0) {
            root.flushCallbacks();
            return;
        }

        root.capturing = true;
        root.capturePath = root.dir + "/shot-" + Date.now() + ".jpg";
        grabProc.command = ["sh", "-c", 'mkdir -p "$1" && exec maim -u -f jpg -m 8 "$2"', "sh", root.dir, root.capturePath];
        grabProc.running = true;
        grabTimeout.restart();
    }

    function flushCallbacks() {
        const callbacks = root.pendingCallbacks;
        root.pendingCallbacks = [];
        for (const cb of callbacks) {
            try {
                cb();
            } catch (e) {
                console.warn("X11WindowPreviews: callback failed:", e);
            }
        }
    }

    function applyCapture(ok) {
        grabTimeout.stop();
        root.capturing = false;
        if (ok) {
            const next = {};
            const liveIds = X11Wm.windows.map(w => w.id);
            // Keep older shots of windows that still exist but weren't on screen
            for (const id in root.previews) {
                if (liveIds.indexOf(id) !== -1)
                    next[id] = root.previews[id];
            }
            const source = "file://" + root.capturePath;
            for (const w of root.captureWindows) {
                next[w.id] = {
                    source: source,
                    rect: Qt.rect(Math.max(0, w.x), Math.max(0, w.y), w.width, w.height)
                };
            }
            root.previews = next;
            root.removeUnusedShots();
        }
        root.flushCallbacks();
    }

    function removeUnusedShots() {
        const keep = [];
        for (const id in root.previews) {
            const name = root.previews[id].source.split("/").pop();
            if (keep.indexOf(name) === -1)
                keep.push(name);
        }
        Quickshell.execDetached(["sh", "-c", 'cd "$1" 2>/dev/null || exit 0; shift; for f in shot-*.jpg; do keep=0; for k in "$@"; do [ "$f" = "$k" ] && keep=1; done; [ $keep = 1 ] || rm -f -- "$f"; done', "sh", root.dir].concat(keep));
    }

    Process {
        id: grabProc
        onExited: (exitCode, exitStatus) => {
            if (!root.capturing)
                return;
            if (exitCode !== 0)
                console.warn("X11WindowPreviews: maim exited with code", exitCode);
            root.applyCapture(exitCode === 0);
        }
    }

    // Never hold the overview back for long if maim hangs
    Timer {
        id: grabTimeout
        interval: 400
        onTriggered: {
            root.capturing = false;
            root.flushCallbacks();
        }
    }

    // Refresh the cache once a newly shown workspace has painted
    Timer {
        id: settleTimer
        interval: 700
        onTriggered: {
            if (Visibilities.currentActiveModule === "")
                root.capture(null);
        }
    }

    Connections {
        target: X11Wm
        enabled: root.enabled
        function onCurrentDesktopChanged() {
            settleTimer.restart();
        }
    }

    Component.onCompleted: {
        if (!Platform.isX11)
            return;
        // Shots from a previous run are stale: start clean
        Quickshell.execDetached(["sh", "-c", 'rm -f -- "$1"/shot-*.jpg', "sh", root.dir]);
        settleTimer.restart();
    }
}
