pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Display-server detection.
//
// Berserker targets Wayland compositors but also runs on X11 window managers
// (i3, XFCE). Some Quickshell features only exist on one platform: the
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
    // XFCE on X11 (xfwm4, xfdesktop, xfce4-session, ...), from the desktop
    // list the session sets. isX11 stays true there: the generic X11 code
    // keeps working, and isXfce picks XFCE's own tools where it has them
    // (xfdesktop for the wallpaper, xfconf for keybinds, xflock4, ...).
    readonly property bool isXfce: root.isX11 && (Quickshell.env("XDG_CURRENT_DESKTOP") || "").split(":").some(d => d.trim().toUpperCase() === "XFCE")

    // The sessions Berserker supports, both run as plain Quickshell: X11 and
    // Hyprland. Backend calls go to LocalBackend and Quickshell's own
    // services (notifications, tray, apps). Use isX11 / isHyprland for code
    // that wraps one platform's tools (xprop, maim, feh / Quickshell.Hyprland,
    // grim, awww), and standalone for "a supported session".
    readonly property bool standalone: root.isX11 || root.isHyprland

    // Running in a virtual machine (containers don't count). Asked once, in the
    // background: false until systemd-detect-virt answers, and if it can't.
    property bool isVm: false

    Process {
        command: ["systemd-detect-virt", "--vm"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const virt = this.text.trim();
                root.isVm = virt !== "" && virt !== "none";
            }
        }
    }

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
