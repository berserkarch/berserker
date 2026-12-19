import QtQuick
import Quickshell.Io
import Quickshell.Wayland as QsWayland
import qs.modules.globals
import qs.modules.services

// isIdle turns true after `timeout` seconds without input. X11 polls the X
// server's input idle time (`xprintidle`, the screensaver extension);
// Hyprland uses Quickshell's ext-idle-notify monitor. With
// respectInhibitors, caffeine and uncorked audio playback keep it false.
Item {
    id: root

    property bool enabled: true
    property real timeout: 0
    property bool respectInhibitors: true
    property bool isIdle: false

    readonly property bool active: root.enabled && root.timeout > 0
    readonly property bool caffeine: root.respectInhibitors && LocalBackend.states.caffeine === true

    onActiveChanged: {
        if (!root.active)
            root.isIdle = false;
    }

    // ---- Hyprland ----

    Loader {
        active: Platform.isHyprland && root.active
        sourceComponent: QsWayland.IdleMonitor {
            timeout: root.timeout
            respectInhibitors: root.respectInhibitors
            onIsIdleChanged: root.isIdle = isIdle && !root.caffeine
        }
    }

    // ---- X11 ----

    Timer {
        interval: 1000
        running: Platform.isX11 && root.active
        repeat: true
        onTriggered: {
            if (!x11Process.running)
                x11Process.running = true;
        }
    }

    Process {
        id: x11Process
        command: ["xprintidle"]
        stdout: StdioCollector {
            id: x11Stdout
        }
        onExited: code => {
            if (code !== 0 || !root.active)
                return;
            const ms = parseInt(x11Stdout.text.trim());
            if (isNaN(ms))
                return;
            const idle = ms >= Math.round(root.timeout * 1000) && !root.caffeine;
            if (idle !== root.isIdle)
                root.isIdle = idle;
        }
    }

    // ---- media playback ----

    // Uncorked playback streams, ignoring speech/audio-system clients.
    Timer {
        interval: 5000
        running: root.respectInhibitors && root.active
        repeat: true
        onTriggered: {
            if (!mediaCheck.running)
                mediaCheck.running = true;
        }
    }

    Process {
        id: mediaCheck
        command: ["sh", "-c", "pactl list sink-inputs 2>/dev/null | awk '"
            + "/^Sink Input #/{if(c&&!b)n++;c=0;b=0} /Corked: no/{c=1} "
            + "/application.name = \"(speech-dispatcher|pipewire|wireplumber|sndio|galene)/{b=1} "
            + "END{print n+0}'"]
        stdout: StdioCollector {
            id: mediaStdout
        }
        onExited: code => {
            if (code === 0 && parseInt(mediaStdout.text.trim()) > 0)
                root.isIdle = false;
        }
    }
}
