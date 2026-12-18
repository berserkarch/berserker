import QtQuick
import Quickshell.Io
import Quickshell.Wayland as QsWayland
import qs.modules.globals
import qs.modules.services

Item {
    id: root

    property bool enabled: true
    property real timeout: 0
    property bool respectInhibitors: true
    property bool isIdle: false

    property var _monitorId: 0
    property bool _initialized: false

    property var _createProcess: Process {
        id: _createProcess
        command: ["sh", "-c", ""]
        running: false
        stdout: StdioCollector {
            id: _createStdout
        }
        onExited: (code) => {
            if (code === 0 && _createStdout.text) {
                try {
                    var json = JSON.parse(_createStdout.text.trim());
                    _monitorId = json.id;
                    _initialized = true;
                    _startPolling();
                } catch (e) {
                    console.error("Failed to parse idle monitor response:", _createStdout.text, e);
                }
            } else {
                console.error("Failed to create idle monitor: code=", code, "output:", _createStdout.text);
            }
        }
    }

    property var _getProcess: Process {
        id: _getProcess
        command: ["sh", "-c", ""]
        running: false
        stdout: StdioCollector {
            id: _getStdout
        }
        onExited: (code) => {
            if (code === 0 && _getStdout.text) {
                try {
                    var json = JSON.parse(_getStdout.text.trim());
                    if (json.is_idle !== undefined && json.is_idle !== root.isIdle) {
                        root.isIdle = json.is_idle;
                    }
                } catch (e) {
                }
            }
        }
    }

    property var _updateProcess: Process {
        id: _updateProcess
        command: ["sh", "-c", ""]
        running: false
        stdout: StdioCollector {
            id: _updateStdout
        }
        onExited: (code) => {
            if (code === 0) {
                root._checkIdle();
            }
        }
    }

    property var _destroyProcess: Process {
        id: _destroyProcess
        command: ["sh", "-c", ""]
        running: false
        stdout: StdioCollector {
            id: _destroyStdout
        }
        onExited: (code) => {
            _monitorId = 0;
            _initialized = false;
        }
    }

    // berserkerctl's idle monitors use Wayland's ext-idle-notify. On X11 poll the
    // X server's input idle time instead (screensaver extension); on Hyprland
    // use Quickshell's own ext-idle-notify monitor.
    readonly property bool _useX11: Platform.isX11
    readonly property bool _useWayland: Platform.isHyprland

    Loader {
        active: root._useWayland && root.enabled && root.timeout > 0
        sourceComponent: QsWayland.IdleMonitor {
            timeout: root.timeout
            respectInhibitors: root.respectInhibitors
            // Caffeine keeps the session awake, as on X11.
            onIsIdleChanged: root.isIdle = isIdle && !(root.respectInhibitors && LocalBackend.states.caffeine === true)
        }
        onActiveChanged: {
            if (!active)
                root.isIdle = false;
        }
    }

    property var _x11Process: Process {
        id: _x11Process
        command: ["xprintidle"]
        running: false
        stdout: StdioCollector {
            id: _x11Stdout
        }
        onExited: (code) => {
            if (code !== 0)
                return;
            var ms = parseInt(_x11Stdout.text.trim());
            if (isNaN(ms))
                return;
            // Caffeine keeps the session awake.
            var idle = ms >= Math.round(root.timeout * 1000) && !(root.respectInhibitors && LocalBackend.states.caffeine === true);
            if (idle !== root.isIdle)
                root.isIdle = idle;
        }
    }

    function _initMonitor() {
        if (_useWayland || _initialized || !enabled || timeout <= 0) return;

        if (_useX11) {
            _initialized = true;
            _startPolling();
            return;
        }

        var timeoutMs = Math.round(timeout * 1000);
        var respect = respectInhibitors ? 1 : 0;
        var en = enabled ? 1 : 0;

        var cmd = "berserkerctl system idle-monitor-create " + timeoutMs + " " + respect + " " + en;
        _createProcess.command = ["sh", "-c", cmd];
        _createProcess.running = true;
    }

    function _destroyMonitor() {
        if (_monitorId > 0) {
            var cmd = "berserkerctl system idle-monitor-destroy " + _monitorId;
            _destroyProcess.command = ["sh", "-c", cmd];
            _destroyProcess.running = true;
        }
    }

    function _startPolling() {
        pollTimer.running = true;
    }

    function _stopPolling() {
        pollTimer.running = false;
    }

    function _checkIdle() {
        if (_useWayland) return;
        if (_useX11) {
            if (_initialized && !_x11Process.running)
                _x11Process.running = true;
            return;
        }
        if (!_initialized || _monitorId === 0) return;

        var cmd = "berserkerctl system idle-monitor-get " + _monitorId;
        _getProcess.command = ["sh", "-c", cmd];
        _getProcess.running = true;
    }

    function _checkMediaInhibitor() {
        if (!root.respectInhibitors) return;

        var cmd = "berserkerctl system media-inhibit-check";
        if (Platform.standalone) {
            // Uncorked playback streams, ignoring speech/audio-system clients.
            cmd = "pactl list sink-inputs 2>/dev/null | awk '"
                + "/^Sink Input #/{if(c&&!b)n++;c=0;b=0} /Corked: no/{c=1} "
                + "/application.name = \"(speech-dispatcher|pipewire|wireplumber|sndio|galene)/{b=1} "
                + "END{if(c&&!b)n++; printf \"{\\\"count\\\": %d}\", n+0}'";
        }
        _mediaCheckProcess.command = ["sh", "-c", cmd];
        _mediaCheckProcess.running = true;
    }

    property var _mediaCheckProcess: Process {
        id: _mediaCheckProcess
        command: ["sh", "-c", ""]
        running: false
        stdout: StdioCollector {
            id: _mediaCheckStdout
        }
        onExited: (code) => {
            if (code === 0 && _mediaCheckStdout.text) {
                try {
                    var json = JSON.parse(_mediaCheckStdout.text.trim());
                    if (json.count > 0) {
                        root.isIdle = false;
                    }
                } catch (e) {}
            }
        }
    }

    Timer {
        id: mediaCheckTimer
        interval: 5000
        running: true
        repeat: true
        onTriggered: root._checkMediaInhibitor()
    }

    function _updateMonitor() {
        if (_useWayland) return;
        if (_useX11) {
            // The threshold is read on every poll.
            if (!enabled || timeout <= 0)
                _stopPolling();
            else
                _startPolling();
            return;
        }
        if (!enabled || timeout <= 0 || _monitorId === 0) {
            _stopPolling();
            return;
        }

        var timeoutMs = Math.round(timeout * 1000);
        var respect = respectInhibitors ? 1 : 0;
        var en = enabled ? 1 : 0;

        var cmd = "berserkerctl system idle-monitor-update " + _monitorId + " " + timeoutMs + " " + respect + " " + en;
        _updateProcess.command = ["sh", "-c", cmd];
        _updateProcess.running = true;
    }

    Timer {
        id: pollTimer
        interval: 1000
        running: false
        repeat: true
        onTriggered: root._checkIdle()
    }

    onEnabledChanged: {
        if (!enabled) {
            _destroyMonitor();
            _stopPolling();
            if (_useX11)
                _initialized = false;
            isIdle = false;
        } else if (timeout > 0) {
            _initMonitor();
        }
    }

    onTimeoutChanged: {
        if (timeout > 0 && enabled) {
            if (_initialized) {
                _updateMonitor();
            } else {
                _initMonitor();
            }
        }
    }

    onRespectInhibitorsChanged: {
        if (_initialized) {
            _updateMonitor();
        }
    }

    Component.onDestruction: {
        _destroyMonitor();
    }

    Component.onCompleted: {
        if (enabled && timeout > 0) {
            _initMonitor();
        }
    }
}