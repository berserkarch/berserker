import QtQuick
import QtQuick.Window
import Quickshell
import qs.modules.globals
import qs.modules.services

// X11 stacking and focus for a Quickshell PanelWindow. Place it inside the
// window; it does nothing on Wayland.
//
// On X11 Quickshell maps every PanelWindow as a _NET_WM_WINDOW_TYPE_DOCK
// window. i3 reserves a dock's full height as dock area, so a full-screen
// overlay would swallow the whole screen. This helper turns the window
// into an override-redirect window that bypasses the window manager, which
// is how layer-shell surfaces behave on Wayland:
//
//   - `stackLayer` mirrors WlrLayer (Background, Bottom, Top, Overlay); the
//     X11Stacking service keeps windows in that order.
//   - `keyboardFocus: true` gives the window X input focus while set and
//     hands focus back to the window manager's active window afterwards
//     (equivalent of WlrKeyboardFocus.Exclusive).
Item {
    id: root

    property int stackLayer: X11Stacking.layerOverlay
    property bool keyboardFocus: false

    visible: false
    width: 0
    height: 0

    readonly property var targetWindow: Window.window
    property var configuredWindow: null
    property bool holdingFocus: false
    // Assigned once in configure(); a binding would re-run nextId().
    property string x11Title: ""

    function configure() {
        if (!Platform.isX11)
            return;
        if (root.x11Title === "")
            root.x11Title = "berserker-x11-" + X11Stacking.nextId();
        const win = root.targetWindow;
        if (!win || win === root.configuredWindow)
            return;
        if (root.configuredWindow)
            X11Stacking.unregister(root.configuredWindow);

        const bypass = Qt.BypassWindowManagerHint;
        if ((win.flags & bypass) !== bypass) {
            win.flags = win.flags | bypass;
            // Flags are read when the native window is mapped. If it is
            // already on screen (mapped as a dock), unmap it and map it
            // again on a later tick so the X server sees override-redirect.
            if (win.visible) {
                win.visible = false;
                remapTimer.target = win;
                remapTimer.restart();
            }
        }
        // A unique title lets xdotool address this window (QML can't read
        // its X window id).
        win.title = root.x11Title;
        root.configuredWindow = win;
        X11Stacking.register(win, root.stackLayer);
        root.applyFocus();
    }

    function applyFocus() {
        const win = root.configuredWindow;
        if (!Platform.isX11 || !win || !win.visible)
            return;
        if (root.keyboardFocus) {
            // Panels default to focusable: false, which sets
            // WindowDoesNotAcceptFocus; Qt ignores requestActivate() then.
            if (win.flags & Qt.WindowDoesNotAcceptFocus)
                win.flags = win.flags & ~Qt.WindowDoesNotAcceptFocus;
            // Qt sets X input focus with the last X event time it saw. When
            // Berserker is triggered from outside (keybinding, `berserker run`)
            // that time predates i3's last focus change and the X server
            // ignores the request, so set focus with CurrentTime instead.
            win.requestActivate();
            Quickshell.execDetached(["xdotool", "search", "--name", "^" + root.x11Title + "$", "windowfocus"]);
            root.holdingFocus = true;
        } else if (root.holdingFocus) {
            root.holdingFocus = false;
            win.flags = win.flags | Qt.WindowDoesNotAcceptFocus;
            // Give focus back to the window the window manager considers
            // active. xfwm4 (and others) clear _NET_ACTIVE_WINDOW once an
            // override-redirect window takes focus; then activate the last
            // window that had focus instead, if it is on this desktop (else
            // activating it would switch desktops). i3 keeps the hint, and
            // with none set (an empty workspace) focus stays where it is.
            const onThisDesktop = w => !w.hidden && (w.desktop === -1 || w.desktop === X11Wm.currentDesktop);
            const last = X11Wm.isI3 ? "" : X11Wm.focusOrder.find(id => X11Wm.windows.some(w => w.id === id && onThisDesktop(w))) || "";
            Quickshell.execDetached(["sh", "-c", 'w=$(xdotool getactivewindow 2>/dev/null); '
                + 'if [ -n "$w" ] && [ "$w" != 0 ]; then xdotool windowfocus "$w"; '
                + 'elif [ -n "$1" ]; then xdotool windowactivate "$1"; fi', "sh", last]);
        }
    }

    onTargetWindowChanged: root.configure()
    onStackLayerChanged: {
        if (root.configuredWindow)
            X11Stacking.register(root.configuredWindow, root.stackLayer);
    }
    onKeyboardFocusChanged: root.applyFocus()
    Component.onCompleted: root.configure()
    Component.onDestruction: {
        if (root.configuredWindow)
            X11Stacking.unregister(root.configuredWindow);
    }

    Timer {
        id: remapTimer
        property var target: null
        interval: 0
        onTriggered: {
            if (target) {
                target.visible = true;
                target = null;
            }
        }
    }

    // Focus requests need the window mapped; retry once it settles.
    Timer {
        id: focusRetry
        interval: 150
        onTriggered: root.applyFocus()
    }

    Connections {
        target: root.configuredWindow
        ignoreUnknownSignals: true
        function onVisibleChanged() {
            const win = root.configuredWindow;
            if (win && win.visible) {
                X11Stacking.bump(win);
                root.applyFocus();
                if (root.keyboardFocus)
                    focusRetry.restart();
            }
        }
    }
}
