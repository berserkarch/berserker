pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import qs.modules.globals

// Notification store for standalone sessions (X11, Hyprland), answering the same Notification.*
// calls berserkerctl serves on Wayland, so Notifications.qml works unchanged.
//
// System notifications come from Quickshell's NotificationServer. On start
// Berserker stops any other daemon (dunst, mako, ...) and claims
// org.freedesktop.Notifications itself.
Singleton {
    id: root

    // Emitted as ("notifications.<kind>", data), like berserkerctl events.
    signal event(string service, var data)

    property bool dnd: false
    property bool serverActive: false
    property int nextId: 1

    // id -> raw notification object (see toRaw)
    property var store: ({})
    // id -> Quickshell Notification, for actions and closing
    property var serverNotifs: ({})
    // id -> Timer
    property var timers: ({})

    readonly property int defaultTimeout: 5000

    // ---- calls ----

    function call(method, params, callback) {
        const reply = (result, error) => {
            if (callback)
                Qt.callLater(() => callback(result, error));
        };
        const id = Number(params.id);
        switch (method) {
        case "Notification.History": {
            const items = Object.keys(root.store).map(k => root.store[k]);
            items.sort((a, b) => a.time - b.time);
            reply(items, undefined);
            return;
        }
        case "Notification.DND":
            reply({enabled: root.dnd}, undefined);
            return;
        case "Notification.SetDND":
            root.dnd = !!params.enabled;
            reply({ok: true}, undefined);
            return;
        case "Notification.Send":
            reply({id: root.add(Object.assign({}, params), null)}, undefined);
            return;
        case "Notification.Pause":
            root.timers[id]?.stop();
            reply({ok: true}, undefined);
            return;
        case "Notification.Resume":
            if (root.store[id]?.popup)
                root.timers[id]?.restart();
            reply({ok: true}, undefined);
            return;
        case "Notification.Dismiss":
            root.close(id, 2);
            reply({ok: true}, undefined);
            return;
        case "Notification.Delete":
            root.remove(id);
            reply({ok: true}, undefined);
            return;
        case "Notification.Clear":
            for (const key of Object.keys(root.store))
                root.remove(Number(key), true);
            root.event("notifications.cleared", {});
            reply({ok: true}, undefined);
            return;
        case "Notification.Action": {
            const n = root.serverNotifs[id];
            const action = n ? (n.actions || []).find(a => a.identifier === params.actionId) : null;
            if (action)
                action.invoke();
            root.event("notifications.action", {type: "action-invoked", actionId: params.actionId, notification: root.store[id] || {id: id}});
            reply({ok: true}, undefined);
            return;
        }
        default:
            reply(null, "not available on X11: " + method);
        }
    }

    // ---- store ----

    function urgencyName(value) {
        if (value === NotificationUrgency.Critical || value === "critical")
            return "critical";
        if (value === NotificationUrgency.Low || value === "low")
            return "low";
        return "normal";
    }

    function add(raw, serverNotif, existingId) {
        let id = existingId || 0;
        if (!id && raw.replaceKey) {
            for (const key in root.store) {
                if (root.store[key].replaceKey === raw.replaceKey) {
                    id = Number(key);
                    break;
                }
            }
        }
        if (!id)
            id = root.nextId++;
        raw.id = id;
        raw.time = Date.now();
        raw.urgency = root.urgencyName(raw.urgency);
        raw.popup = raw.popup !== false && !root.dnd;
        raw.actions = raw.actions || [];
        root.store[id] = raw;
        if (serverNotif)
            root.serverNotifs[id] = serverNotif;
        root.event("notifications.received", {type: "received", notification: raw});

        // Critical notifications stay until dismissed.
        const timeout = raw.urgency === "critical" ? 0 : (Number(raw.expireTimeout) > 0 ? Number(raw.expireTimeout) : root.defaultTimeout);
        root.timers[id]?.destroy();
        delete root.timers[id];
        if (raw.popup && timeout > 0) {
            const timer = timerComponent.createObject(root, {notifId: id, interval: timeout});
            root.timers[id] = timer;
            timer.start();
        }
        root.scheduleSave();
        return id;
    }

    // reason: 1 expired, 2 dismissed
    function close(id, reason) {
        const raw = root.store[id];
        root.timers[id]?.destroy();
        delete root.timers[id];
        if (!raw)
            return;
        raw.popup = false;
        root.event("notifications.closed", {type: "closed", reason: reason, notification: raw});
        root.scheduleSave();
    }

    function remove(id, quiet) {
        root.timers[id]?.destroy();
        delete root.timers[id];
        const n = root.serverNotifs[id];
        delete root.serverNotifs[id];
        const raw = root.store[id];
        delete root.store[id];
        if (n) {
            try {
                n.dismiss();
            } catch (e) {}
        }
        if (raw && !quiet)
            root.event("notifications.deleted", {type: "deleted", notification: {id: id}});
        root.scheduleSave();
    }

    // ---- history on disk (like berserkerctl's notifications.json) ----

    readonly property int historyLimit: 100
    property bool historyLoaded: false

    function scheduleSave() {
        if (root.historyLoaded)
            saveTimer.restart();
    }

    function saveHistory() {
        const items = Object.keys(root.store).map(k => root.store[k]);
        items.sort((a, b) => a.time - b.time);
        const kept = items.slice(-root.historyLimit).map(raw => ({
            id: raw.id,
            time: raw.time,
            appName: raw.appName || "",
            appIcon: raw.appIcon || "",
            summary: raw.summary || "",
            body: raw.body || "",
            // Images served by Quickshell from memory don't survive a restart.
            image: String(raw.image || "").startsWith("image://") ? "" : (raw.image || ""),
            urgency: raw.urgency,
            replaceKey: raw.replaceKey || ""
        }));
        historyFile.setText(JSON.stringify(kept));
    }

    function loadHistory(text) {
        let items = [];
        try {
            items = JSON.parse(text);
        } catch (e) {}
        if (!Array.isArray(items))
            items = [];
        for (const item of items) {
            const id = Number(item.id);
            if (!id || root.store[id])
                continue;
            // From an earlier session: no popup, and its sender is gone, so no actions.
            item.popup = false;
            item.actions = [];
            root.store[id] = item;
            root.nextId = Math.max(root.nextId, id + 1);
        }
        root.historyLoaded = true;
        root.event("notifications.reloaded", {});
    }

    Timer {
        id: saveTimer
        interval: 500
        onTriggered: root.saveHistory()
    }

    FileView {
        id: historyFile
        path: Platform.standalone ? Platform.stateHome + "/berserker/notifications.json" : ""
        blockLoading: false
        atomicWrites: true
        onLoaded: root.loadHistory(historyFile.text())
        onLoadFailed: root.loadHistory("[]")
    }

    Component {
        id: timerComponent
        Timer {
            property int notifId: 0
            onTriggered: root.close(notifId, 1)
        }
    }

    // ---- D-Bus server: Berserker takes over system notifications ----
    //
    // Whatever daemon owns org.freedesktop.Notifications (dunst, mako, ...)
    // is stopped so Berserker's server can claim the name. While Berserker
    // holds it, daemons started later fail to get it. Another Quickshell
    // instance is left alone, so it can't take down someone's bar.
    readonly property string takeoverScript: `
owner() {
    dbus-send --session --print-reply --dest=org.freedesktop.DBus /org/freedesktop/DBus \\
        org.freedesktop.DBus.GetConnectionUnixProcessID string:org.freedesktop.Notifications 2>/dev/null \\
        | awk '/uint32/ {print $2}'
}
pid=$(owner)
[ -z "$pid" ] && { echo "free"; exit 0; }
comm=$(cat /proc/$pid/comm 2>/dev/null)
[ "$pid" = "$PPID" ] && { echo "free"; exit 0; }
# Another Quickshell: left alone, but on a restart (qs kill; qs -p) the old
# instance still holds the name while it exits, so give it time to go.
case "$comm" in qs|quickshell)
    for i in $(seq 30); do
        [ -z "$(owner)" ] && { echo "free"; exit 0; }
        sleep 0.1
    done
    echo "kept $comm"; exit 0;;
esac
# XFCE's daemon may run as a user unit: stop that too, so systemd doesn't
# count it as failed or start it again.
case "$comm" in xfce4-notifyd)
    systemctl --user stop xfce4-notifyd.service 2>/dev/null;;
esac
kill "$pid" 2>/dev/null
for i in $(seq 30); do
    [ -z "$(owner)" ] && { echo "took $comm"; exit 0; }
    sleep 0.1
done
kill -9 "$pid" 2>/dev/null; sleep 0.3
echo "took $comm"`

    Process {
        id: takeover
        command: ["bash", "-c", root.takeoverScript]
        stdout: StdioCollector {
            onStreamFinished: {
                const result = this.text.trim();
                if (result.startsWith("kept")) {
                    console.warn("LocalNotifications: another Quickshell (" + result.substring(5) + ") owns notifications; showing only Berserker's own notifications");
                    return;
                }
                if (result.startsWith("took"))
                    console.info("LocalNotifications: stopped " + (result.substring(5) || "the previous daemon") + " to take over notifications");
                root.serverActive = true;
            }
        }
    }

    Component.onCompleted: {
        if (Platform.standalone)
            takeover.running = true;
    }

    Loader {
        active: root.serverActive
        sourceComponent: NotificationServer {
            keepOnReload: false
            actionsSupported: true
            actionIconsSupported: true
            bodySupported: true
            bodyMarkupSupported: true
            bodyHyperlinksSupported: true
            bodyImagesSupported: true
            imageSupported: true
            persistenceSupported: true

            onNotification: n => {
                n.tracked = true;
                const toRaw = () => ({
                    appName: n.appName || "Unknown",
                    appIcon: n.appIcon || "",
                    summary: n.summary || "",
                    body: n.body || "",
                    image: n.image || "",
                    urgency: n.urgency,
                    expireTimeout: n.expireTimeout > 0 ? n.expireTimeout * 1000 : 0,
                    actions: (n.actions || []).map(a => ({identifier: a.identifier, text: a.text}))
                });
                const id = root.add(toRaw(), n);

                // A sender can replace a notification (notify-send -r, volume
                // and progress popups): Quickshell updates this object in place
                // instead of emitting a new one, so re-publish it under the same id.
                let pending = false;
                const refresh = () => {
                    if (pending)
                        return;
                    pending = true;
                    Qt.callLater(() => {
                        pending = false;
                        if (root.serverNotifs[id] === n)
                            root.add(toRaw(), n, id);
                    });
                };
                n.summaryChanged.connect(refresh);
                n.bodyChanged.connect(refresh);
                n.appIconChanged.connect(refresh);
                n.imageChanged.connect(refresh);
                n.urgencyChanged.connect(refresh);
                n.actionsChanged.connect(refresh);

                // The sender closed it (CloseNotification, or after an action):
                // take it off screen but keep it in history, like other daemons.
                n.closed.connect(() => {
                    if (root.serverNotifs[id] === n) {
                        delete root.serverNotifs[id];
                        if (root.store[id]) {
                            root.store[id].actions = [];
                            root.close(id, 2);
                        }
                    }
                });
            }
        }
    }
}
