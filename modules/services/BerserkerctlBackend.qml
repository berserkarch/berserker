pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.modules.globals
import qs.modules.services

Singleton {
    id: root

    property list<var> applications: []
    property bool applicationsReady: false
    property var iconPaths: ({})
    property int applicationLoadSerial: 0
    property int requestSerial: 0
    property int subscriptionHandle: -1

    signal eventReceived(string service, var data)

    function call(method, params, callback) {
        if (Platform.standalone) {
            root.callX11(method, params || {}, callback);
            return;
        }
        BackendService.call("berserkerctl.call", {
            method: method,
            params: params || {}
        }, callback);
    }

    function imageUrl(path) {
        if (!path) return "";
        const value = String(path);
        return value.startsWith("/") ? "file://" + value : value;
    }

    function mergeIconPaths(paths) {
        const normalized = {};
        for (const name in paths || {})
            normalized[name] = root.imageUrl(paths[name]);
        root.iconPaths = Object.assign({}, root.iconPaths, normalized);
    }

    function loadApplications(callback) {
        if (Platform.standalone) {
            root.loadApplicationsX11(callback);
            return;
        }
        const serial = ++root.applicationLoadSerial;
        call("Application.Top", {limit: 0}, (entries, error) => {
            if (serial !== root.applicationLoadSerial) return;
            if (error) {
                console.warn("BerserkerctlBackend: failed to list applications:", error);
                if (callback) callback([], error);
                return;
            }
            const names = [...new Set((entries || []).map(entry => entry.icon).filter(icon => !!icon))];
            call("Icon.ResolveMany", {
                names: names,
                size: 48,
                scale: 1
            }, (paths, iconError) => {
                if (serial !== root.applicationLoadSerial) return;
                if (iconError) console.warn("BerserkerctlBackend: failed to resolve application icons:", iconError);
                root.mergeIconPaths(paths);
                const mapped = (entries || []).map(entry => root.mapApplication(entry));
                root.applications = mapped;
                root.applicationsReady = true;
                if (callback) callback(mapped, "");
            });
        });
    }

    function searchApplications(query, callback) {
        if (Platform.standalone) {
            if (callback) callback(root.searchApplicationsX11(query), "");
            return;
        }
        const serial = ++root.requestSerial;
        call("Application.Search", {
            query: query,
            limit: 10
        }, (entries, error) => {
            if (serial !== root.requestSerial) return;
            if (error) {
                console.warn("BerserkerctlBackend: application search failed:", error);
                if (callback) callback([], error);
                return;
            }
            const names = [...new Set((entries || []).map(entry => entry.icon).filter(icon => !!icon))];
            call("Icon.ResolveMany", {names: names, size: 48, scale: 1}, (paths, iconError) => {
                if (serial !== root.requestSerial) return;
                if (iconError) console.warn("BerserkerctlBackend: failed to resolve search icons:", iconError);
                root.mergeIconPaths(paths);
                if (callback) callback((entries || []).map(entry => root.mapApplication(entry)), "");
            });
        });
    }

    function mapApplication(entry) {
        const icon = entry.icon || "application-x-executable";
        return Object.assign({}, entry, {
            icon: icon,
            iconPath: root.imageUrl(root.iconPaths[icon] || entry.iconPath) || "image://icon/" + icon,
            comment: entry.comment || "",
            categories: entry.categories || [],
            execString: entry.exec || "",
            runInTerminal: entry.terminal === true,
            execute: function () { root.launchApplication(entry.id); }
        });
    }

    function resolveIcon(name, size, callback) {
        if (!name) {
            if (callback) callback("");
            return;
        }
        if (Object.prototype.hasOwnProperty.call(root.iconPaths, name)) {
            if (callback) callback(root.iconPaths[name] || "");
            return;
        }
        if (Platform.standalone) {
            const path = root.iconPathX11(name);
            root.iconPaths[name] = path;
            root.iconPaths = Object.assign({}, root.iconPaths);
            if (callback) callback(path);
            return;
        }
        call("Icon.Resolve", {name: name, size: size || 48, scale: 1}, (result, error) => {
            if (error) {
                if (callback) callback("");
                return;
            }
            const path = root.imageUrl(result?.path || "");
            root.iconPaths[name] = path;
            root.iconPaths = Object.assign({}, root.iconPaths);
            if (callback) callback(path);
        });
    }

    function launchApplication(id, actionId, uris, callback) {
        if (Platform.standalone) {
            const error = root.launchApplicationX11(id, actionId);
            if (callback) callback(error ? null : {ok: true}, error);
            return;
        }
        call("Application.Launch", {
            id: id,
            actionId: actionId || "",
            uris: uris || []
        }, (result, error) => {
            if (error) console.warn("BerserkerctlBackend: application launch failed:", error);
            else root.loadApplications();
            if (callback) callback(result, error);
        });
    }

    // ---- X11: .desktop entries through Quickshell's DesktopEntries ----

    // Launch counts, persisted in states.json under "appUsage".
    property var usage: ({})

    function iconPathX11(name) {
        if (!name) return "";
        if (String(name).startsWith("/")) return "file://" + name;
        return Quickshell.iconPath(name, true) || "";
    }

    function entryToApplication(entry) {
        const icon = entry.icon || "application-x-executable";
        const path = root.iconPathX11(icon);
        if (path) root.iconPaths[icon] = path;
        return {
            id: entry.id,
            name: entry.name,
            genericName: entry.genericName || "",
            comment: entry.comment || "",
            icon: icon,
            iconPath: path || "image://icon/application-x-executable",
            categories: entry.categories || [],
            keywords: entry.keywords || [],
            startupWMClass: entry.startupClass || "",
            command: entry.command || [],
            execString: entry.execString || "",
            runInTerminal: entry.runInTerminal === true,
            exec: entry.execString || "",
            terminal: entry.runInTerminal === true,
            execute: function () { root.launchApplicationX11(entry.id); }
        };
    }

    function visibleEntries() {
        const values = DesktopEntries.applications.values || [];
        const seen = {};
        const result = [];
        for (let i = 0; i < values.length; i++) {
            const e = values[i];
            if (!e || e.noDisplay || seen[e.id]) continue;
            seen[e.id] = true;
            result.push(e);
        }
        return result;
    }

    function loadApplicationsX11(callback) {
        const apps = root.visibleEntries().map(e => root.entryToApplication(e));
        apps.sort((a, b) => (root.usage[b.id] || 0) - (root.usage[a.id] || 0) || a.name.localeCompare(b.name));
        root.iconPaths = Object.assign({}, root.iconPaths);
        root.applications = apps;
        root.applicationsReady = true;
        if (callback) callback(apps, "");
    }

    // Ranks prefix and word matches above substring and subsequence
    // matches; launch counts break ties.
    function searchApplicationsX11(query) {
        const q = String(query || "").toLowerCase().trim();
        if (!root.applicationsReady) root.loadApplicationsX11();
        if (!q) return root.applications.slice(0, 10);
        const subsequence = (text, needle) => {
            let j = 0;
            for (let i = 0; i < text.length && j < needle.length; i++)
                if (text[i] === needle[j]) j++;
            return j === needle.length;
        };
        const scored = [];
        for (const app of root.applications) {
            const name = app.name.toLowerCase();
            const extra = [app.genericName, app.comment, app.id, app.execString].concat(app.keywords).join(" ").toLowerCase();
            let score = 0;
            if (name === q) score = 1000;
            else if (name.startsWith(q)) score = 800;
            else if (name.split(/[\s\-_.]+/).some(w => w.startsWith(q))) score = 600;
            else if (name.indexOf(q) !== -1) score = 400;
            else if (extra.indexOf(q) !== -1) score = 200;
            else if (subsequence(name, q)) score = 100;
            if (score > 0) scored.push({app: app, score: score + Math.min(root.usage[app.id] || 0, 50)});
        }
        scored.sort((a, b) => b.score - a.score || a.app.name.localeCompare(b.app.name));
        return scored.slice(0, 10).map(s => s.app);
    }

    function launchApplicationX11(id, actionId) {
        const entry = DesktopEntries.heuristicLookup(String(id || "").replace(/\.desktop$/, ""))
            || root.visibleEntries().find(e => e.id === id);
        if (!entry) return "application not found: " + id;
        if (actionId) {
            const action = (entry.actions || []).find(a => a.id === actionId);
            if (action) action.execute();
            else entry.execute();
        } else {
            entry.execute();
        }
        root.recordUsageX11(entry.id);
        return "";
    }

    function recordUsageX11(id) {
        if (!id) return;
        const next = Object.assign({}, root.usage);
        next[id] = (next[id] || 0) + 1;
        root.usage = next;
        LocalBackend.call("config.stateSet", {key: "appUsage", value: next});
        Qt.callLater(() => root.loadApplicationsX11());
    }

    function callX11(method, params, callback) {
        const reply = (result, error) => { if (callback) Qt.callLater(() => callback(result, error)); };
        switch (method) {
        case "Application.RecordUsage":
            root.recordUsageX11(params.id);
            reply({ok: true}, undefined);
            return;
        case "Icon.Resolve":
            reply({path: root.iconPathX11(params.name)}, undefined);
            return;
        default:
            reply(null, "not available on X11: " + method);
        }
    }

    Connections {
        target: Platform.standalone ? DesktopEntries.applications : null
        function onValuesChanged() { reloadX11.restart(); }
    }

    Timer {
        id: reloadX11
        interval: 300
        onTriggered: root.loadApplicationsX11()
    }

    Component.onCompleted: {
        if (Platform.standalone) {
            LocalBackend.call("config.statesGet", {}, states => {
                root.usage = (states && states.appUsage) || {};
                root.loadApplicationsX11();
            });
            return;
        }
        subscriptionHandle = BackendService.addSubscription(["berserkerctl"], (service, data) => {
            if (service === "applications.changed") root.loadApplications();
            root.eventReceived(service, data);
        });
        Qt.callLater(() => root.loadApplications());
    }

    Component.onDestruction: {
        if (subscriptionHandle >= 0) BackendService.removeSubscription(subscriptionHandle);
    }
}
