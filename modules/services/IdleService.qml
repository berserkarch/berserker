pragma Singleton

import QtQuick
import QtQml
import Quickshell
import qs.config
import qs.modules.globals

Singleton {
    id: root

    // General Idle Settings
    property string lockCmd: Config.system.idle.general.lock_cmd ?? "berserker lock"
    property string beforeSleepCmd: Config.system.idle.general.before_sleep_cmd ?? "loginctl lock-session"
    property string afterSleepCmd: Config.system.idle.general.after_sleep_cmd ?? "berserker screen on"

    // LocalBackend watches logind (sleep inhibitor, PrepareForSleep and the
    // session's Lock signal) and emits SUSPEND/WAKE/LOCK events that drive
    // the state below.
    property int sleepSubscription: -1

    // Keep LocalBackend's copy of the commands in sync.
    function syncSleepCommands() {
        BackendService.call("sleep.setCommands", {
            before: root.beforeSleepCmd,
            after: root.afterSleepCmd,
            lock: root.lockCmd
        });
    }

    // XFCE's own daemons handle idle: xfce4-power-manager dims, blanks and
    // suspends, xfce4-screensaver locks (also before sleep). Berserker's
    // idle steps and sleep commands stay off there, so nothing runs twice;
    // a lock request still goes to XFCE's locker (LockscreenService).
    readonly property bool sessionHandlesIdle: Platform.isXfce

    function handleSleepEvent(service, data) {
        if (service !== "sleep" || !data) return;
        const event = data.event;
        // The configured commands run here, mapped to tools by x11Command
        if (event === "SUSPEND") {
            if (!root.sessionHandlesIdle)
                root.lockBeforeSleep();
            SuspendManager.onPrepareForSleep();
            if (!root.sessionHandlesIdle)
                root.executeCommand(root.beforeSleepCmd);
        } else if (event === "WAKE") {
            SuspendManager.onWakingUp();
            if (!root.sessionHandlesIdle)
                root.executeCommand(root.afterSleepCmd);
        } else if (event === "LOCK") {
            root.executeCommand(root.lockCmd);
        }
    }

    Component.onCompleted: {
        root.sleepSubscription = BackendService.addSubscription(["sleep"], (service, data) => root.handleSleepEvent(service, data));
        syncSleepCommands();
    }

    // Master Idle Logic
    property int elapsedIdleTime: 0
    property var triggeredListeners: [] // Keeps track of indices that have fired

    // Master Monitor: Detects "absence of activity" almost immediately
    property var masterMonitor: IdleMonitor {
        id: masterMonitor
        enabled: !root.sessionHandlesIdle
        timeout: 1 // 1 second threshold to consider the session "idle"
        respectInhibitors: true

        onIsIdleChanged: {
            if (isIdle) {
                idleTimer.start();
            } else {
                idleTimer.stop();
                root.resetIdleState();
            }
        }
    }

    property var idleTimer: Timer {
        id: idleTimer
        interval: 1000 // 1 second tick
        repeat: true
        onTriggered: {
            root.elapsedIdleTime += 1;
            root.checkListeners();
        }
    }

    // Plain `qs` on X11 has no berserker binary: map its idle commands to the
    // shell's own lock and standard X11 tools.
    function x11Command(cmd) {
        const c = cmd.trim();
        if (c === "berserker lock" || c === "loginctl lock-session") {
            LockscreenService.lock();
            return "";
        }
        if (Platform.isX11 && c === "berserker screen off") return "xset dpms force off";
        if (Platform.isX11 && c === "berserker screen on") return "xset dpms force on";
        if (c === "berserker suspend") return "systemctl suspend";
        const dim = c.match(/^berserker brightness (\d+)( -s)?$/);
        if (dim) return "brightnessctl -q -s set " + dim[1] + "%";
        if (c === "berserker brightness -r") return "brightnessctl -q -r";
        // Older configs (from before the X11 port) use berserkerctl, which the standalone shell lacks
        const axDim = c.match(/^berserkerctl brightness save\s*&&\s*berserkerctl brightness set ([0-9.]+)$/);
        if (axDim) {
            const v = parseFloat(axDim[1]);
            return "brightnessctl -q -s set " + Math.round(v <= 1 ? v * 100 : v) + "%";
        }
        if (c === "berserkerctl brightness restore") return "brightnessctl -q -r";
        return c;
    }

    function executeCommand(cmd) {
        if (!cmd) return;
        if (Platform.standalone) {
            cmd = root.x11Command(cmd);
            if (!cmd) return;
        }
        
        // Escape backslashes and quotes for the QML string
        let escapedCmd = cmd.replace(/\\/g, "\\\\").replace(/"/g, '\\"');
        
        try {
            let proc = Qt.createQmlObject(`
                import Quickshell.Io
                Process {
                    command: ["sh", "-c", "${escapedCmd}"]
                    running: true
                    onExited: destroy()
                }
            `, root, "dynamicProc");
        } catch (e) {
            console.error("Failed to create process for command:", cmd, e);
        }
    }

    function shouldUseInternalSleepLock() {
        const cmd = (root.beforeSleepCmd || "").trim();
        return cmd === "loginctl lock-session"
            || cmd === "loginctl lock-sessions"
            || cmd === "berserker lock";
    }

    function lockBeforeSleep() {
        if (root.shouldUseInternalSleepLock()) {
            LockscreenService.lock();
        }
    }

    function checkListeners() {
        let listeners = Config.system.idle.listeners;
        for (let i = 0; i < listeners.length; i++) {
            let listener = listeners[i];
            let tVal = listener.timeout || 60;

            // If time matches and hasn't been triggered yet
            if (root.elapsedIdleTime >= tVal && !root.triggeredListeners.includes(i)) {
                if (listener.onTimeout) {
                    console.log("Idle timer " + tVal + "s reached: " + listener.onTimeout);
                    root.executeCommand(listener.onTimeout);
                }
                root.triggeredListeners.push(i);
            }
        }
    }

    function resetIdleState() {
        let listeners = Config.system.idle.listeners;

        // Execute resume commands for all triggered listeners
        // We iterate backwards to undo latest states first (optional preference)
        for (let i = root.triggeredListeners.length - 1; i >= 0; i--) {
            let idx = root.triggeredListeners[i];
            let listener = listeners[idx];

            if (listener && listener.onResume) {
                console.log("Idle resuming (undoing " + (listener.timeout || 0) + "s): " + listener.onResume);
                root.executeCommand(listener.onResume);
            }
        }

        // Reset counters
        root.elapsedIdleTime = 0;
        root.triggeredListeners = [];
    }
}
