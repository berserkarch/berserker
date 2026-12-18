pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.modules.globals

// Power profiles for the standalone shell (X11, Hyprland), answering the
// powerprofile.* calls the Go daemon served, through powerprofilesctl
// (power-profiles-daemon). Without it the profiles are reported as
// unavailable and the UI hides them.
Singleton {
    id: root

    readonly property var known: ["power-saver", "balanced", "performance"]

    // Set by LocalBackend: delivers "powerprofile.state" to subscribers.
    property var notify: null

    property bool available: false
    property string profile: ""
    property var profiles: []

    function state() {
        return root.available
            ? {available: true, backend: "powerprofilesctl", profile: root.profile, profiles: root.profiles}
            : {available: false, backend: "", profile: "", profiles: []};
    }

    // `powerprofilesctl list` marks the active profile with "*" and ends
    // each profile name with ":".
    function parseList(text) {
        const seen = {};
        let active = "";
        for (const raw of text.split("\n")) {
            const isActive = raw.trim().startsWith("*");
            const name = raw.trim().replace(/^\*/, "").trim().replace(/:$/, "");
            if (root.known.indexOf(name) === -1)
                continue;
            seen[name] = true;
            if (isActive)
                active = name;
        }
        return {profiles: root.known.filter(p => seen[p]), active: active};
    }

    // Reads the profiles; done() runs once they're known.
    function detect(done) {
        LocalBackend.run(["sh", "-c", "powerprofilesctl list 2>/dev/null"], (code, text) => {
            const parsed = code === 0 ? root.parseList(text) : {profiles: [], active: ""};
            root.available = parsed.profiles.length > 0;
            root.profiles = parsed.profiles;
            root.profile = parsed.active;
            if (done)
                done();
        });
    }

    function publish() {
        if (root.notify)
            root.notify("powerprofile.state", root.state());
    }

    function call(method, params, reply) {
        switch (method) {
        case "powerprofile.current":
            root.detect(() => {
                const s = root.state();
                reply(root.available ? {available: true, backend: s.backend, profile: s.profile} : {available: false}, undefined);
            });
            return;
        case "powerprofile.available":
            root.detect(() => {
                const s = root.state();
                reply(root.available ? {available: true, backend: s.backend, profiles: s.profiles} : {available: false, profiles: []}, undefined);
            });
            return;
        case "powerprofile.set": {
            const wanted = String(params.profile || "");
            if (root.known.indexOf(wanted) === -1)
                return reply(null, "unknown profile: " + wanted);
            LocalBackend.run(["powerprofilesctl", "set", wanted], code => {
                if (code !== 0)
                    return reply(null, "powerprofilesctl set " + wanted + " failed");
                root.detect(() => {
                    root.publish();
                    reply(root.state(), undefined);
                });
            });
            return;
        }
        default:
            reply(null, "not available in the standalone shell: " + method);
        }
    }
}
