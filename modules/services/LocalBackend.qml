pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.globals

// The shell's backend, in QML (X11 and Hyprland; there is no daemon).
// BackendService forwards calls and subscriptions here; each method wraps
// standard command line tools, here or in the Local* service its prefix
// routes to. Methods that are not implemented answer with an error, so
// callers fall back to their defaults.
Singleton {
    id: root

    // "<prefix>.<method>" calls handled by a Local* service. Each has
    // call(method, params, reply); one with a `notify` property gets the
    // emit function for its events.
    readonly property var routes: ({
            clipboard: LocalClipboard,
            screenshot: LocalScreenshot,
            ocr: LocalOcr,
            recorder: LocalRecorder,
            powerprofile: LocalPowerProfile,
            hackmode: LocalHackMode,
            linkpreview: LocalLinkPreview
        })

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string stateDir: Platform.stateHome + "/berserker"

    // ---- calls ----

    function call(method, params, callback) {
        const reply = (result, error) => {
            if (callback)
                Qt.callLater(() => callback(result, error));
        };
        switch (method) {
        case "config.statesGet":
            reply(Object.assign({}, root.states), undefined);
            return;
        case "config.stateGet":
            reply({key: params.key, value: root.states[params.key]}, undefined);
            return;
        case "config.stateSet":
            root.states[params.key] = params.value;
            root.saveStates();
            reply({ok: true}, undefined);
            return;
        case "config.statesSet":
            Object.assign(root.states, params.data || {});
            root.saveStates();
            reply({ok: true}, undefined);
            return;
        case "weather.get":
            root.fetchWeather(params.location || "", reply);
            return;
        case "nightlight.get":
            reply(root.nightLight(), undefined);
            return;
        case "nightlight.toggle":
            root.setNightLight({enabled: !root.nightLight().active});
            reply(root.nightLight(), undefined);
            return;
        case "nightlight.set":
            root.setNightLight(params);
            reply(root.nightLight(), undefined);
            return;
        case "caffeine.get":
            reply({inhibit: root.states.caffeine === true}, undefined);
            return;
        case "caffeine.set":
            root.setCaffeine(params.inhibit === true);
            reply({inhibit: root.states.caffeine === true}, undefined);
            return;
        case "clipboard.copyText":
            Quickshell.execDetached(["sh", "-c", Platform.isHyprland ? 'printf "%s" "$1" | wl-copy' : 'printf "%s" "$1" | xclip -selection clipboard', "sh", String(params.text ?? "")]);
            reply({ok: true}, undefined);
            return;
        case "network.status":
            root.networkStatus(status => reply(status, undefined));
            return;
        case "network.networks":
            root.run(["nmcli", "-g", "ACTIVE,SIGNAL,FREQ,SSID,BSSID,SECURITY", "device", "wifi", "list"], (code, out) => {
                reply(code === 0 ? root.parseWifiList(out) : [], undefined);
            });
            return;
        case "network.rescan":
            root.run(["nmcli", "device", "wifi", "rescan"], code => reply({ok: code === 0}, undefined));
            return;
        case "network.connect": {
            const ssid = params.ssid || "";
            if (ssid === "") {
                reply({error: "missing ssid"}, undefined);
                return;
            }
            // With a password, connect with it directly (creates or updates
            // the saved profile); without one, rely on a saved profile.
            const argv = ["nmcli", "device", "wifi", "connect", ssid];
            if (params.password)
                argv.push("password", params.password);
            root.run(["sh", "-c", '"$@" 2>&1', "sh"].concat(argv), (code, out) => {
                if (code === 0)
                    reply({ok: true}, undefined);
                else if (/Secrets were required|password|802-11-wireless-security/i.test(out))
                    reply({need_password: true}, undefined);
                else
                    reply({error: out.trim()}, undefined);
                root.refreshNetwork();
            });
            return;
        }
        case "network.disconnect":
            root.run(["nmcli", "connection", "down", "id", params.ssid || ""], () => {
                reply({ok: true}, undefined);
                root.refreshNetwork();
            });
            return;
        case "network.enable":
            // Answer with the full network state:
            // NetworkService applies the reply as its new state
            root.run(["nmcli", "radio", "wifi", params.enabled ? "on" : "off"], (code, out) => {
                root.networkStatus(st => {
                    reply(st, code === 0 ? undefined : out);
                    root.emit("network.state", st);
                });
                root.refreshNetwork();
            });
            return;
        case "sleep.setCommands":
            // IdleService runs these itself on X11 (mapped to X11 tools)
            reply({ok: true}, undefined);
            return;
        default: {
            const service = root.routes[method.split(".")[0]];
            if (service) {
                service.call(method, params, reply);
                return;
            }
            reply(null, "not available in the standalone shell: " + method);
        }
        }
    }

    // Clipboard history records from startup, not only while its UI is open.
    Component.onCompleted: {
        for (const prefix in root.routes) {
            const service = root.routes[prefix];
            if (service.notify !== undefined)
                service.notify = (event, data) => root.emit(event, data);
        }
    }

    // ---- colour picker: xcolor (X11) or hyprpicker (Hyprland) prints the
    // picked colour; it is copied and shown in a notification ----

    function pickColor() {
        const argv = Platform.isHyprland ? ["hyprpicker", "-f", "hex", "-q", "-b"] : ["xcolor", "-f", "hex"];
        root.run(argv, (code, out) => {
            const color = (out || "").trim().split("\n").pop().trim();
            // Esc cancels with no output
            if (code !== 0 || !/^#?[0-9a-fA-F]{6}$/.test(color))
                return;
            const hex = color.startsWith("#") ? color : "#" + color;
            root.call("clipboard.copyText", {text: hex}, null);
            Notifications.notifyInternal({
                summary: "Color Picker",
                body: hex + " copied to clipboard",
                appName: "Berserker",
                expireTimeout: 3000
            });
        });
    }

    // ---- weather (open-meteo, with ip-api.com
    // GeoIP when no location is set) ----

    function httpGetJson(url, done) {
        const xhr = new XMLHttpRequest();
        xhr.timeout = 20000;
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return;
            if (xhr.status < 200 || xhr.status >= 300) {
                done(null, "HTTP " + xhr.status + " from " + url.split("?")[0]);
                return;
            }
            try {
                done(JSON.parse(xhr.responseText), undefined);
            } catch (e) {
                done(null, "invalid JSON from " + url.split("?")[0]);
            }
        };
        xhr.open("GET", url);
        xhr.send();
    }

    // "City, Region, CC" from whichever parts are present.
    function placeName(parts) {
        const seen = [];
        for (const p of parts) {
            const v = String(p || "").trim();
            if (v !== "" && seen.indexOf(v) === -1)
                seen.push(v);
        }
        return seen.join(", ");
    }

    // Resolves a city name, "lat,lon" or "" (GeoIP) to {lat, lon, name, viaIp}.
    function resolveWeatherCoords(location, done) {
        const loc = location.trim();
        const m = loc.match(/^\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*$/);
        if (m) {
            done({lat: parseFloat(m[1]), lon: parseFloat(m[2]), name: m[1] + ", " + m[2], viaIp: false}, undefined);
        } else if (loc === "") {
            root.httpGetJson("http://ip-api.com/json/", (data, err) => {
                if (err) return done(null, err);
                if (!data || data.status !== "success")
                    return done(null, "geoip: " + ((data && data.message) || "could not determine location"));
                done({lat: data.lat, lon: data.lon, name: root.placeName([data.city, data.regionName, data.countryCode]), viaIp: true}, undefined);
            });
        } else {
            root.httpGetJson("https://geocoding-api.open-meteo.com/v1/search?name=" + encodeURIComponent(loc), (data, err) => {
                if (err) return done(null, err);
                if (!data || !data.results || data.results.length === 0)
                    return done(null, "city not found");
                const r = data.results[0];
                done({lat: r.latitude, lon: r.longitude, name: root.placeName([r.name, r.admin1, r.country_code]), viaIp: false}, undefined);
            });
        }
    }

    function fetchWeather(location, reply) {
        root.resolveWeatherCoords(location, (coords, err) => {
            if (err) {
                reply({error: err}, undefined);
                return;
            }
            const url = "https://api.open-meteo.com/v1/forecast?latitude=" + coords.lat + "&longitude=" + coords.lon
                + "&current_weather=true&daily=temperature_2m_max,temperature_2m_min,sunrise,sunset,weathercode"
                + "&timezone=auto&forecast_days=7";
            root.httpGetJson(url, (data, err2) => {
                if (err2)
                    reply({error: err2}, undefined);
                else if (data && data.error)
                    reply({error: "weather api: " + (data.reason || "error")}, undefined);
                else if (!data || !data.current_weather || !data.daily)
                    reply({error: "invalid response structure"}, undefined);
                else {
                    data.location_name = coords.name || "";
                    data.location_via_ip = coords.viaIp === true;
                    reply(data, undefined);
                }
            });
        });
    }

    // ---- night light (gammastep one-shot; the gamma stays set after it exits) ----

    function nightLight() {
        const s = root.states.nightlight || {};
        return {active: s.active === true, temp: s.temp > 0 ? s.temp : 4500};
    }

    function setNightLight(params) {
        const cur = root.nightLight();
        if (params.enabled !== undefined)
            cur.active = params.enabled === true;
        if (params.temp > 0)
            cur.temp = Math.max(1000, Math.min(25000, Math.round(params.temp)));
        root.states.nightlight = cur;
        root.saveStates();
        root.applyNightLight(cur);
        root.emit("nightlight.state", cur);
    }

    // X11: gammastep sets the gamma once (randr keeps it). Hyprland drops a
    // client's gamma when it exits, so hyprsunset runs for as long as night
    // light is on (hyprsunsetProc below).
    property int hyprsunsetTemp: 0

    // Started by hand, not bound: a binding on running could start it
    // before its command had the new temperature (hyprsunset -t 0 exits),
    // and the exit then breaks the binding.
    Process {
        id: hyprsunsetProc
    }

    function applyNightLight(state) {
        if (Platform.isHyprland) {
            const temp = state.active ? state.temp : 0;
            if (temp === root.hyprsunsetTemp && hyprsunsetProc.running === (temp > 0))
                return;
            root.hyprsunsetTemp = temp;
            // Restart with the new temperature
            hyprsunsetProc.running = false;
            if (temp > 0) {
                hyprsunsetProc.command = Platform.tiedToShell(["hyprsunset", "-t", String(temp)]);
                Qt.callLater(() => hyprsunsetProc.running = true);
            }
            return;
        }
        if (state.active)
            Quickshell.execDetached(["gammastep", "-m", "randr", "-P", "-O", String(state.temp)]);
        else
            Quickshell.execDetached(["gammastep", "-m", "randr", "-x"]);
    }

    // ---- caffeine: keep the screen on (X screensaver + DPMS) and pause idle ----

    function setCaffeine(on) {
        root.states.caffeine = on;
        root.saveStates();
        root.applyCaffeine(on);
        root.emit("caffeine.state", {inhibit: on});
    }

    function applyCaffeine(on) {
        // Hyprland: only Berserker's idle monitor blanks the screen, and it
        // honours states.caffeine itself.
        if (Platform.isHyprland)
            return;
        // XFCE: xfce4-power-manager's presentation mode turns DPMS off and
        // inhibits xfce4-screensaver; plain xset would be undone by xfpm.
        if (Platform.isXfce) {
            Quickshell.execDetached(["xfconf-query", "-c", "xfce4-power-manager", "-p", "/xfce4-power-manager/presentation-mode", "-n", "-t", "bool", "-s", on ? "true" : "false"]);
            return;
        }
        if (on)
            Quickshell.execDetached(["sh", "-c", "xset s off; xset -dpms"]);
        else
            Quickshell.execDetached(["sh", "-c", "xset s on; xset +dpms"]);
    }

    // ---- subscriptions ----

    property var subs: ({})

    function subscribe(key, services, callback) {
        root.subs[key] = {services: services || [], callback: callback, active: true};
        root.subsChanged();
    }

    function setSubscriptionActive(key, active) {
        if (root.subs[key]) {
            root.subs[key].active = active;
            root.subsChanged();
        }
    }

    function unsubscribe(key) {
        delete root.subs[key];
        root.subsChanged();
    }

    function hasSubscriber(service) {
        for (const key in root.subs) {
            const sub = root.subs[key];
            if (sub.active && sub.services.indexOf(service) !== -1)
                return true;
        }
        return false;
    }

    // Deliver an event named "<service>.<event>" to that service's subscribers.
    function emit(event, data) {
        const service = event.split(".")[0];
        for (const key in root.subs) {
            const sub = root.subs[key];
            if (sub.active && sub.services.indexOf(service) !== -1 && sub.callback)
                sub.callback(event, data);
        }
    }

    // ---- process helper ----

    Component {
        id: processComponent
        Process {
            id: proc
            property var done: null
            stdout: StdioCollector {
                id: out
            }
            onExited: code => {
                const cb = proc.done;
                const text = out.text;
                proc.done = null;
                if (cb)
                    cb(code, text);
                proc.destroy();
            }
        }
    }

    // Runs argv and calls done(exitCode, stdout).
    function run(argv, done) {
        const proc = processComponent.createObject(root, {command: argv, done: done});
        proc.running = true;
    }

    // ---- state persistence (states.json) ----

    property var states: ({})

    FileView {
        id: statesFile
        path: root.stateDir + "/states.json"
        blockLoading: true
        printErrors: false
        onLoaded: {
            try {
                const parsed = JSON.parse(statesFile.text() || "{}");
                root.states = parsed && typeof parsed === "object" ? parsed : {};
            } catch (e) {
                console.warn("LocalBackend: states.json is not valid JSON:", e);
                root.states = {};
            }
            root.restoreStates();
        }
        onLoadFailed: root.restoreStates()
    }

    // Re-apply saved night light and caffeine once states.json is read
    // (it loads after Component.onCompleted).
    property bool statesRestored: false

    function restoreStates() {
        if (root.statesRestored)
            return;
        root.statesRestored = true;
        const nl = root.nightLight();
        if (nl.active)
            root.applyNightLight(nl);
        if (root.states.caffeine === true)
            root.applyCaffeine(true);
        LocalHackMode.publish();
    }

    function saveStates() {
        saveTimer.restart();
    }

    Timer {
        id: saveTimer
        interval: 200
        onTriggered: {
            const text = JSON.stringify(root.states, null, 2);
            root.run(["mkdir", "-p", root.stateDir], () => statesFile.setText(text));
        }
    }

    // ---- network (NetworkManager via nmcli) ----

    readonly property string networkScript: [
        "nmcli -t -f TYPE,STATE d status",
        "echo '--'",
        "nmcli -t -f CONNECTIVITY g",
        "echo '--'",
        // Skip the loopback connection newer NetworkManager lists as active
        "nmcli -t -f TYPE,NAME c show --active | grep -v '^loopback:' | head -1 | cut -d: -f2- | sed 's/\\\\:/:/g'",
        "echo '--'",
        "nmcli -t -f IN-USE,SIGNAL device wifi list --rescan no 2>/dev/null | awk -F: '$1==\"*\"{print $2}'",
        "echo '--'",
        "nmcli radio wifi"
    ].join("; ")

    function networkStatus(done) {
        root.run(["sh", "-c", root.networkScript], (code, text) => {
            const parts = text.split("--\n").map(p => p.trim());
            const connectivity = parts[1] || "";
            const st = {
                wifi: false,
                ethernet: false,
                wifi_enabled: (parts[4] || "") === "enabled",
                wifi_status: "",
                network_name: parts[2] || "",
                strength: parseInt(parts[3]) || 0,
                connectivity: connectivity
            };
            for (const line of (parts[0] || "").split("\n")) {
                const idx = line.indexOf(":");
                if (idx < 0)
                    continue;
                const type = line.slice(0, idx);
                const state = line.slice(idx + 1);
                if (type === "ethernet" && state === "connected") {
                    st.ethernet = true;
                } else if (type === "wifi") {
                    if (state === "connected") {
                        st.wifi = connectivity !== "limited";
                        st.wifi_status = connectivity === "limited" ? "limited" : "connected";
                    } else if (state === "connecting") {
                        st.wifi_status = "connecting";
                    } else if (state === "unavailable") {
                        st.wifi_status = "disabled";
                    }
                }
            }
            if (!st.wifi && st.wifi_status === "" && !st.ethernet)
                st.wifi_status = "disconnected";
            done(st);
        });
    }

    // Parses `nmcli -g ACTIVE,SIGNAL,FREQ,SSID,BSSID,SECURITY device wifi list`
    // (colons inside fields are escaped as "\\:"), keeping one entry per SSID:
    // the active one, else the strongest.
    function parseWifiList(text) {
        const seen = {};
        for (const raw of text.split("\n")) {
            const f = raw.replace(/\\:/g, "\u0001").split(":").map(x => x.replace(/\u0001/g, ":"));
            if (f.length < 6 || f[3] === "")
                continue;
            const e = {
                active: f[0] === "yes",
                strength: parseInt(f[1]) || 0,
                frequency: parseInt(f[2]) || 0,
                ssid: f[3],
                bssid: f[4],
                security: f[5]
            };
            const prev = seen[e.ssid];
            if (!prev || (e.active && !prev.active) || (!e.active && !prev.active && e.strength > prev.strength))
                seen[e.ssid] = e;
        }
        return Object.keys(seen).map(k => seen[k]);
    }

    function refreshNetwork() {
        networkDebounce.restart();
    }

    Timer {
        id: networkDebounce
        interval: 300
        onTriggered: root.networkStatus(st => root.emit("network.state", st))
    }

    // ---- sleep / lock (logind) ----
    //
    // Emits "sleep" events { event: SUSPEND | WAKE | LOCK } for IdleService:
    // PrepareForSleep(true/false) from logind's manager, and Lock from this
    // session (`loginctl lock-session`). While subscribed it also holds a
    // sleep *delay* inhibitor, released shortly after SUSPEND, so the lock
    // screen is up before the machine sleeps (xss-lock's
    // --transfer-sleep-lock). logind waits at most InhibitDelayMaxSec (5s).

    property string sessionPath: ""
    property bool sleepPending: false

    Process {
        id: sessionPathReader
        running: Platform.standalone
        command: ["sh", "-c", 'busctl --system call org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager GetSession s "${XDG_SESSION_ID:-auto}" 2>/dev/null || busctl --system call org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager GetSessionByPID u $$']
        stdout: StdioCollector {
            onStreamFinished: {
                const m = this.text.match(/"([^"]+)"/);
                root.sessionPath = m ? m[1] : "";
            }
        }
    }

    function handleLogindSignal(line) {
        // "<object path>: org.freedesktop.login1.<Interface.Signal> (<args>)"
        const m = String(line).match(/^(\S+): org\.freedesktop\.login1\.(Manager\.PrepareForSleep|Session\.Lock) \((.*)\)$/);
        if (!m)
            return;
        if (m[2] === "Manager.PrepareForSleep") {
            if (m[3].startsWith("true")) {
                root.emit("sleep", {event: "SUSPEND"});
                sleepReleaseTimer.restart();
            } else {
                sleepReleaseTimer.stop();
                root.sleepPending = false;
                root.emit("sleep", {event: "WAKE"});
            }
            return;
        }
        // Lock: only this session's, not other users'
        if (root.sessionPath && m[1] !== root.sessionPath)
            return;
        root.emit("sleep", {event: "LOCK"});
    }

    Process {
        id: logindMonitor
        command: Platform.tiedToShell(["gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1"])
        running: Platform.standalone && root.hasSubscriber("sleep")
        stdout: SplitParser {
            onRead: line => root.handleLogindSignal(line)
        }
    }

    Process {
        id: sleepInhibitor
        command: Platform.tiedToShell(["systemd-inhibit", "--what=sleep", "--mode=delay", "--who=Berserker", "--why=Lock the screen before sleep", "sleep", "infinity"])
        // XFCE: xfce4-screensaver / xfce4-power-manager lock before sleep
        running: Platform.standalone && !Platform.isXfce && root.hasSubscriber("sleep") && !root.sleepPending
    }

    // Time for the locker to grab the screen before suspend goes ahead
    Timer {
        id: sleepReleaseTimer
        interval: 800
        onTriggered: root.sleepPending = true
    }

    // `nmcli monitor` prints a line on every NetworkManager change.
    Process {
        id: networkMonitor
        command: Platform.tiedToShell(["nmcli", "monitor"])
        running: root.hasSubscriber("network")
        stdout: SplitParser {
            onRead: _ => root.refreshNetwork()
        }
    }
}
