pragma Singleton

import QtQuick
import Quickshell
import qs.modules.globals

// Keeps Berserker's override-redirect windows stacked like Wayland layers on
// X11 (see X11WindowHelper.qml).
//
// Override-redirect windows aren't managed by the window manager, so i3
// stacks its own frames over them whenever windows open, close or change
// focus. After every compositor state change this service lowers the
// Background/Bottom windows and raises the Top/Overlay ones in layer
// order, so the result matches Background < Bottom < Top < Overlay.
//
// While the screen is locked every window is lowered instead. X11 has no
// lock layer: the locker (i3lock) is just another override-redirect window,
// so raising the bar after some event, or mapping a popup (new windows map
// on top), would put it over the lock screen. Lowering puts it back under
// the locker; nothing else is visible then, and unlocking restacks.
Singleton {
    id: root

    readonly property int layerBackground: 0
    readonly property int layerBottom: 1
    readonly property int layerTop: 2
    readonly property int layerOverlay: 3

    // { window, layer, serial } entries; serial orders windows within a layer.
    property var entries: []
    property int serial: 0
    property int idCounter: 0

    function nextId() {
        return ++root.idCounter;
    }

    function register(win, layer) {
        if (!Platform.isX11 || !win)
            return;
        const next = root.entries.filter(e => e.window !== win);
        next.push({ window: win, layer: layer, serial: ++root.serial });
        root.entries = next;
        root.schedule();
    }

    function unregister(win) {
        root.entries = root.entries.filter(e => e.window !== win);
    }

    // A window that was just shown goes on top of its layer.
    function bump(win) {
        const entry = root.entries.find(e => e.window === win);
        if (entry)
            entry.serial = ++root.serial;
        root.schedule();
    }

    function schedule() {
        if (Platform.isX11)
            restackTimer.restart();
    }

    function restack() {
        const live = root.entries.filter(e => {
            try {
                return e.window && e.window.visible;
            } catch (err) {
                return false;
            }
        });
        if (GlobalStates.lockscreenVisible) {
            live.forEach(e => e.window.lower());
            return;
        }
        // Lower the highest "below" window first so Background ends lowest.
        live.filter(e => e.layer < root.layerTop)
            .sort((a, b) => (b.layer - a.layer) || (b.serial - a.serial))
            .forEach(e => e.window.lower());
        // Raise lowest first so Overlay ends highest.
        live.filter(e => e.layer >= root.layerTop)
            .sort((a, b) => (a.layer - b.layer) || (a.serial - b.serial))
            .forEach(e => e.window.raise());
    }

    // Restack shortly after a change, then once more after Qt and the
    // window manager have processed the map/configure requests.
    Timer {
        id: restackTimer
        interval: 30
        onTriggered: {
            root.restack();
            settleTimer.restart();
        }
    }
    Timer {
        id: settleTimer
        interval: 400
        onTriggered: root.restack()
    }

    Connections {
        target: Platform.isX11 ? BerserkerctlService : null
        function onRawEvent(event) {
            root.schedule();
        }
    }

    // Lowered under the locker when locking; back over ordinary windows
    // once it is gone.
    Connections {
        target: GlobalStates
        function onLockscreenVisibleChanged() {
            root.schedule();
        }
    }
}
