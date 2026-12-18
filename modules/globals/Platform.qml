pragma Singleton

import QtQuick
import Quickshell

// Display-server detection.
//
// Berserker targets Wayland compositors but also runs on X11 window managers
// (i3). Some Quickshell features only exist on one platform: the
// `WlrLayershell` attached object can't be created on X11 (declaring it
// aborts the window's setup), and on X11 every PanelWindow is mapped as a
// dock unless X11WindowHelper says otherwise. Code that touches those
// features branches on these flags.
Singleton {
    id: root

    readonly property string pluginName: Qt.platform.pluginName
    readonly property bool isWayland: pluginName === "wayland" || pluginName.startsWith("wayland-")
    readonly property bool isX11: pluginName === "xcb"
    // Hyprland, from the variable it sets for its clients.
    readonly property bool isHyprland: root.isWayland && (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "") !== ""

    // The shell runs as plain Quickshell, without the Go daemon: on X11 and
    // on Hyprland. Calls the daemon would answer go to LocalBackend and
    // Quickshell's own services (notifications, tray, apps), and features
    // the daemon alone provides are hidden. Use isX11 / isHyprland for code
    // that wraps one platform's tools (xprop, maim, feh / Quickshell.Hyprland,
    // grim, awww), and standalone for "no daemon".
    readonly property bool standalone: root.isX11 || root.isHyprland

    // Where the shell keeps its files: the usual per-user XDG folders
    // (~/.config/berserker, ~/.local/share/berserker, ~/.local/state/berserker,
    // ~/.cache/berserker), so an installed copy works for every user.
    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || (root.home + "/.config")
    readonly property string dataHome: Quickshell.env("XDG_DATA_HOME") || (root.home + "/.local/share")
    readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || (root.home + "/.local/state")
    readonly property string cacheHome: Quickshell.env("XDG_CACHE_HOME") || (root.home + "/.cache")
    // Screenshots taken on X11.
    readonly property string screenshotsDir: root.home + "/Pictures/screenshot"

    // Wraps a long-running command (a monitor, an inhibitor) so it can't
    // outlive the shell: Quickshell doesn't take child processes down when it
    // is killed. A watcher ends the command once the shell (the wrapper's
    // parent) or the wrapper itself is gone; stopping the Process ends it
    // right away, along with its direct children. Output passes through.
    function tiedToShell(argv) {
        // stop: the command's own children first (e.g. a loop's clipnotify)
        return ["sh", "-c", 'p=$PPID; "$@" & c=$!; stop() { pkill -P $c 2>/dev/null; kill $c 2>/dev/null; }; '
            + '(while kill -0 $p 2>/dev/null && kill -0 $$ 2>/dev/null && kill -0 $c 2>/dev/null; do sleep 1; done; stop) & '
            + "trap stop TERM INT HUP; wait $c", "berserker-child"].concat(argv);
    }
}
