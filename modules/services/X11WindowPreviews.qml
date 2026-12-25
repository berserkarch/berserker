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
// One maim grab of the whole screen, taken right before the overview opens
// (so the overview doesn't cover the windows), is cropped per window. Windows
// on hidden workspaces have no preview and show their app icon. The grab can
// hold anything that was on screen, so it only lives in the runtime directory
// (RAM, readable by the user alone) and is deleted when the overview closes.
Singleton {
    id: root

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") ?? ""
    readonly property bool enabled: Platform.isX11 && root.runtimeDir !== "" && (Config.performance?.windowPreview ?? true)
    readonly property string dir: root.runtimeDir + "/berserker-overview"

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

        root.capturing = true;
        clearTimer.stop();
        grabTimeout.restart();
        // The crops need the windows' current positions
        X11Wm.refreshAll(root.grab);
    }

    function grab() {
        if (!root.capturing || grabProc.running)
            return;
        // Windows i3 shows right now: mapped and not minimised
        root.captureWindows = X11Wm.windows.filter(w => w.viewable && !w.hidden && w.width > 0 && w.height > 0);
        if (root.captureWindows.length === 0) {
            root.applyCapture(false);
            return;
        }
        root.capturePath = root.dir + "/shot-" + Date.now() + ".jpg";
        // Also removes a grab left behind by a shell that was killed
        grabProc.command = ["sh", "-c", 'umask 077; mkdir -p "$1" && rm -f -- "$1"/shot-*.jpg && exec maim -u -f jpg -m 8 "$2"', "sh", root.dir, root.capturePath];
        grabProc.running = true;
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
        const next = {};
        if (ok) {
            for (const w of root.captureWindows) {
                next[w.id] = {
                    source: "file://" + root.capturePath,
                    rect: Qt.rect(Math.max(0, w.x), Math.max(0, w.y), w.width, w.height)
                };
            }
        }
        root.previews = next;
        root.flushCallbacks();
        root.clearUnlessOpen();
    }

    // The delay lets the closing animation finish with its previews.
    function clearUnlessOpen() {
        if (Visibilities.currentActiveModule === "overview")
            clearTimer.stop();
        else if (root.capturePath !== "")
            clearTimer.restart();
    }

    function removeShot() {
        if (root.capturePath !== "")
            Quickshell.execDetached(["rm", "-f", "--", root.capturePath]);
        root.capturePath = "";
    }

    Timer {
        id: clearTimer
        interval: 1000
        onTriggered: {
            root.previews = {};
            root.removeShot();
        }
    }

    Connections {
        target: Visibilities
        enabled: Platform.isX11
        function onCurrentActiveModuleChanged() {
            if (!root.capturing)
                root.clearUnlessOpen();
        }
    }

    Process {
        id: grabProc
        onExited: (exitCode, exitStatus) => {
            if (!root.capturing) {
                // Too late: the overview opened without it
                root.removeShot();
                return;
            }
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
}
