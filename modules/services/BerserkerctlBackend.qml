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

    function call(method, params, callback) {
        root.callX11(method, params || {}, callback);
    }

    function imageUrl(path) {
        if (!path) return "";
        const value = String(path);
        return value.startsWith("/") ? "file://" + value : value;
    }

    function loadApplications(callback) {
        root.loadApplicationsX11(callback);
    }

    function searchApplications(query, callback) {
        if (callback) callback(root.searchApplicationsX11(query), "");
    }

    function resolveIcon(name, size, callback) {
        if (!name) {
            if (callback) callback("");
            return;
        }
        if (!Object.prototype.hasOwnProperty.call(root.iconPaths, name)) {
            root.iconPaths[name] = root.iconPathX11(name);
            root.iconPaths = Object.assign({}, root.iconPaths);
        }
        if (callback) callback(root.iconPaths[name] || "");
    }

    function launchApplication(id, actionId, uris, callback) {
        const error = root.launchApplicationX11(id, actionId);
        if (callback) callback(error ? null : {ok: true}, error);
    }

    // ---- .desktop entries through Quickshell's DesktopEntries ----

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
            reply(null, "not available: " + method);
        }
    }

    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { reloadX11.restart(); }
    }

    Timer {
        id: reloadX11
        interval: 300
        onTriggered: root.loadApplicationsX11()
    }

    Component.onCompleted: {
        LocalBackend.call("config.statesGet", {}, states => {
            root.usage = (states && states.appUsage) || {};
            root.loadApplicationsX11();
        });
    }
}
