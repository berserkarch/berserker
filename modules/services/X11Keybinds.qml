pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.modules.globals
import "../../config/KeybindActions.js" as KeybindActions

// Shell keybinds on i3.
//
// i3 can't take bindings at runtime, so the shell's own binds from
// binds.json (Berserker UI, media, audio, brightness, lock, user
// commands) are written as an i3 config file that the user's i3 config
// includes, then i3 is reloaded. Window and workspace binds stay in the
// i3 config itself.
//
// i3 treats a key bound twice as a config error, so any key the i3
// config already binds is left out (the i3 bind wins) and listed in
// `skipped` for the Binds panel.
Singleton {
    id: root

    readonly property bool enabled: Platform.isX11 && X11Wm.isI3
    readonly property string bindsFile: Platform.configHome + "/berserker/i3-binds.conf"
    readonly property string includeLine: "include " + root.bindsFile

    // Whether the i3 config includes bindsFile (else binds can't apply)
    property bool included: false
    // Reload i3 after the pending write of bindsFile
    property bool reloadPending: false
    // Binds left out: [{ name, path, keys, reason }]; path as in
    // binds.json: "berserker.<name>", "berserker.system.<name>", "custom.<i>"
    property var skipped: []
    // path -> why that bind isn't active, for the Binds panel rows
    readonly property var skippedByPath: {
        const map = {};
        for (const s of root.skipped)
            map[s.path] = map[s.path] ? map[s.path] + "; " + s.reason : s.reason;
        return map;
    }
    property int written: 0

    readonly property var modMap: ({
            "SUPER": "Mod4",
            "WIN": "Mod4",
            "META": "Mod4",
            "MOD4": "Mod4",
            "CTRL": "Ctrl",
            "CONTROL": "Ctrl",
            "ALT": "Mod1",
            "MOD1": "Mod1",
            "SHIFT": "Shift"
        })
    readonly property var modOrder: ["Mod4", "Ctrl", "Mod1", "Shift"]
    readonly property var keyMap: ({
            "SPACE": "space",
            "TAB": "Tab",
            "ESCAPE": "Escape",
            "ESC": "Escape",
            "RETURN": "Return",
            "ENTER": "Return",
            "PERIOD": "period",
            "COMMA": "comma",
            "MINUS": "minus",
            "EQUAL": "equal",
            "PLUS": "plus",
            "SLASH": "slash",
            "BACKSLASH": "backslash",
            "SEMICOLON": "semicolon",
            "APOSTROPHE": "apostrophe",
            "GRAVE": "grave",
            "BRACKETLEFT": "bracketleft",
            "BRACKETRIGHT": "bracketright",
            "BACKSPACE": "BackSpace",
            "DELETE": "Delete",
            "INSERT": "Insert",
            "HOME": "Home",
            "END": "End",
            "PAGE_UP": "Prior",
            "PAGEUP": "Prior",
            "PRIOR": "Prior",
            "PAGE_DOWN": "Next",
            "PAGEDOWN": "Next",
            "NEXT": "Next",
            "PRINT": "Print",
            "LEFT": "Left",
            "RIGHT": "Right",
            "UP": "Up",
            "DOWN": "Down"
        })
    // Modifier keys bindable on their own: keysym and its modifier. Bound
    // with --release, i3 fires only on a clean tap, not after a combo
    // that used the modifier (Super+n doesn't open the launcher).
    readonly property var modifierKeys: ({
            "SUPER_L": ["Super_L", "Mod4"],
            "SUPER_R": ["Super_R", "Mod4"],
            "SUPER": ["Super_L", "Mod4"],
            "META_L": ["Super_L", "Mod4"],
            "META_R": ["Super_R", "Mod4"],
            "ALT_L": ["Alt_L", "Mod1"],
            "ALT_R": ["Alt_R", "Mod1"],
            "ALT": ["Alt_L", "Mod1"],
            "CONTROL_L": ["Control_L", "Ctrl"],
            "CONTROL_R": ["Control_R", "Ctrl"],
            "CTRL": ["Control_L", "Ctrl"],
            "SHIFT_L": ["Shift_L", "Shift"],
            "SHIFT_R": ["Shift_R", "Shift"],
            "SHIFT": ["Shift_L", "Shift"]
        })

    function refresh() {
        applyTimer.restart();
    }

    // ---- translation ----

    function shellQuote(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'";
    }

    function ipc(call) {
        return "qs ipc -p " + root.shellQuote(Quickshell.shellDir) + " call " + call;
    }

    // Command for i3's exec, or { error } when it has no X11 equivalent
    function translateCommand(arg) {
        const a = String(arg ?? "").trim();
        let m;
        if ((m = a.match(/^berserker run (\S+)$/)))
            return {cmd: root.ipc("berserker run " + m[1])};
        if ((m = a.match(/^berserker toggle (\S+)$/)))
            return {cmd: root.ipc("berserker toggle " + m[1])};
        if (a === "berserker reload") {
            const dir = root.shellQuote(Quickshell.shellDir);
            return {cmd: "qs kill -p " + dir + "; qs -d -p " + dir};
        }
        if (a === "berserker quit")
            return {cmd: "qs kill -p " + root.shellQuote(Quickshell.shellDir)};
        if (a === "loginctl lock-session" || a === "berserker lock")
            return {cmd: root.ipc("lockscreen lock")};
        if (a.indexOf("brightness-up") !== -1 || /^berserker brightness \+/.test(a))
            return {cmd: root.ipc("berserker run brightness-up")};
        if (a.indexOf("brightness-down") !== -1 || /^berserker brightness -\d/.test(a))
            return {cmd: root.ipc("berserker run brightness-down")};
        if (a === "berserkerctl monitor set-dpms 0 0")
            return {cmd: "sleep 0.5; xset dpms force off"};
        if (a === "berserkerctl monitor set-dpms 0 1")
            return {cmd: "xset dpms force on"};
        if (a.startsWith("berserkerctl ") || a.startsWith("berserker "))
            return {error: "no X11 equivalent for \"" + a + "\""};
        if (a === "")
            return {error: "empty command"};
        return {cmd: a};
    }

    // i3 quoted string: only \ and " are escaped
    function i3Exec(cmd) {
        return "exec --no-startup-id \"" + cmd.replace(/\\/g, "\\\\").replace(/"/g, "\\\"") + "\"";
    }

    // { combo, id } for binds.json key, or { error }
    function translateKey(keyObj) {
        const rawKey = String(keyObj?.key ?? "").trim();
        if (rawKey === "")
            return {error: "no key set"};
        if (/^(mouse|switch:)/i.test(rawKey))
            return {error: "mouse and switch binds aren't supported on i3"};
        const modKey = root.modifierKeys[rawKey.toUpperCase()];
        if (modKey) {
            // Tap of the modifier itself; other modifiers held can't apply
            for (const mod of (keyObj.modifiers ?? [])) {
                if (root.modMap[String(mod).toUpperCase()] !== modKey[1])
                    return {error: "a modifier key with other modifiers isn't supported on i3"};
            }
            return {combo: modKey[0], id: root.comboId([], modKey[0]), release: true};
        }

        const mods = [];
        for (const mod of (keyObj.modifiers ?? [])) {
            const mapped = root.modMap[String(mod).toUpperCase()];
            if (!mapped)
                return {error: "unknown modifier " + mod};
            if (mods.indexOf(mapped) === -1)
                mods.push(mapped);
        }
        mods.sort((a, b) => root.modOrder.indexOf(a) - root.modOrder.indexOf(b));

        let key = root.keyMap[rawKey.toUpperCase()];
        if (!key) {
            if (/^F\d{1,2}$/i.test(rawKey))
                key = "F" + rawKey.slice(1);
            else if (rawKey.length === 1)
                key = rawKey.toLowerCase();
            else
                key = rawKey;
        }
        const combo = mods.concat([key]).join("+");
        return {combo: combo, id: root.comboId(mods, key)};
    }

    // Comparable identity of a key combination, as i3 sees duplicates
    function comboId(mods, key) {
        const normalized = mods.map(m => m === "Control" ? "Ctrl" : m).filter(m => m !== "").slice().sort();
        return normalized.join("+") + "|" + String(key).toLowerCase();
    }

    // Top-level `bindsym` keys in the other i3 config files: combo id -> file
    function parseI3Binds(configs) {
        const bound = {};
        const modNames = ["Mod1", "Mod2", "Mod3", "Mod4", "Mod5", "Shift", "Control", "Ctrl", "Lock"];
        for (const conf of configs) {
            let depth = 0;
            for (const rawLine of String(conf.text).split("\n")) {
                const line = rawLine.trim();
                if (line === "" || line.startsWith("#"))
                    continue;
                if (line === "}") {
                    depth = Math.max(0, depth - 1);
                    continue;
                }
                if (line.endsWith("{")) {
                    depth++;
                    continue;
                }
                if (depth > 0)
                    continue;
                const m = line.match(/^bindsym\s+((?:--\S+\s+)*)(\S+)\s+/);
                if (!m)
                    continue;
                const parts = m[2].split("+");
                const key = parts.pop();
                const mods = parts.filter(p => modNames.indexOf(p) !== -1);
                bound[root.comboId(mods, key)] = conf.path;
            }
        }
        return bound;
    }

    // ---- generation ----

    function collectBinds() {
        const adapter = Config.keybindsLoader.adapter;
        const list = [];
        const berserker = adapter?.berserker;
        if (berserker) {
            for (const name in berserker) {
                if (name !== "system" && berserker[name] && berserker[name].key !== undefined)
                    list.push({name: name, path: "berserker." + name, keys: [berserker[name]], actions: [berserker[name].action || berserker[name]], enabled: true});
            }
            const system = berserker.system ?? {};
            for (const name in system) {
                if (system[name] && system[name].key !== undefined)
                    list.push({name: name, path: "berserker.system." + name, keys: [system[name]], actions: [system[name].action || system[name]], enabled: true});
            }
        }
        const custom = adapter?.custom ?? [];
        for (let i = 0; i < custom.length; i++) {
            const bind = custom[i];
            const path = "custom." + i;
            if (bind.keys && bind.actions)
                list.push({name: bind.name || "", path: path, keys: bind.keys, actions: bind.actions, enabled: bind.enabled !== false});
            else
                list.push({name: bind.name || "", path: path, keys: [bind], actions: [bind], enabled: bind.enabled !== false});
        }
        return list;
    }

    function generate(i3Bound) {
        const lines = ["# Generated by Berserker from binds.json. Don't edit: change", "# shortcuts in Berserker's Settings > Binds instead.", ""];
        const skipped = [];
        const used = {};
        const keyLabel = k => ((k.modifiers ?? []).concat([k.key ?? ""])).join(" + ");

        for (const bind of root.collectBinds()) {
            // Hidden from the panel on X11 (window management, lid switches,
            // screen recording...): nothing to write or report
            if (!bind.enabled || !KeybindActions.isX11Bind(bind))
                continue;

            const commands = [];
            let release = false;
            let error = "";
            for (const action of bind.actions) {
                if (!KeybindActions.isX11Action(action))
                    continue;
                const resolved = KeybindActions.resolveAction(action);
                if (!resolved || resolved.dispatcher !== "exec") {
                    error = "no X11 equivalent";
                    continue;
                }
                if (resolved.flags.indexOf("m") !== -1) {
                    error = "mouse binds aren't supported on i3";
                    continue;
                }
                const t = root.translateCommand(resolved.argument);
                if (t.error) {
                    error = t.error;
                    continue;
                }
                if (resolved.flags.indexOf("r") !== -1)
                    release = true;
                commands.push(root.i3Exec(t.cmd));
            }

            for (const keyObj of bind.keys) {
                const label = keyLabel(keyObj);
                if (commands.length === 0) {
                    skipped.push({name: bind.name, path: bind.path, keys: label, reason: error || "no X11 equivalent"});
                    continue;
                }
                const k = root.translateKey(keyObj);
                if (k.error) {
                    skipped.push({name: bind.name, path: bind.path, keys: label, reason: k.error});
                    continue;
                }
                if (i3Bound[k.id]) {
                    skipped.push({name: bind.name, path: bind.path, keys: label, reason: "already bound in " + i3Bound[k.id]});
                    continue;
                }
                if (used[k.id]) {
                    skipped.push({name: bind.name, path: bind.path, keys: label, reason: "same key as " + used[k.id]});
                    continue;
                }
                used[k.id] = bind.name || label;
                lines.push("bindsym " + (release || k.release ? "--release " : "") + k.combo + " " + commands.join("; "));
            }
        }

        if (skipped.length > 0) {
            lines.push("");
            lines.push("# Left out:");
            for (const s of skipped)
                lines.push("#   " + (s.name ? s.name + " " : "") + "(" + s.keys + "): " + s.reason);
        }
        return {text: lines.join("\n") + "\n", skipped: skipped};
    }

    // ---- applying ----

    Timer {
        id: applyTimer
        interval: 300
        onTriggered: {
            if (!root.enabled || !Config.keybindsLoader.loaded)
                return;
            configReader.running = true;
        }
    }

    // i3's own view of its config: every file, variables already replaced
    Process {
        id: configReader
        command: ["i3-msg", "-r", "-t", "get_config"]
        stdout: StdioCollector {
            onStreamFinished: {
                let data = null;
                try {
                    data = JSON.parse(this.text);
                } catch (e) {
                    console.warn("X11Keybinds: can't read the i3 config:", e);
                    return;
                }
                const ours = path => String(path).endsWith("/berserker/i3-binds.conf");
                const files = data.included_configs ?? [];
                const others = files.filter(f => !ours(f.path)).map(f => ({
                            path: f.path,
                            text: f.variable_replaced_contents ?? f.raw_contents ?? ""
                        }));
                if (others.length === 0)
                    others.push({path: "the i3 config", text: data.config ?? ""});
                // Loaded by i3, or named by an include line: on a first
                // login the file doesn't exist yet when i3 reads its config
                const includeRe = /^\s*include\s+.*berserker\/i3-binds\.conf\s*$/m;
                root.included = files.some(f => ours(f.path)) || others.some(f => includeRe.test(f.text));

                const result = root.generate(root.parseI3Binds(others));
                root.skipped = result.skipped;
                // i3 already has the current file loaded
                if (result.text === (bindsView.text() ?? ""))
                    return;
                // i3 is reloaded once the file is on disk (bindsView.onSaved)
                root.reloadPending = root.included;
                bindsView.setText(result.text);
                root.written++;
            }
        }
    }

    FileView {
        id: bindsView
        path: Platform.isX11 ? root.bindsFile : ""
        blockLoading: true
        atomicWrites: true
        printErrors: false
        onSaved: {
            if (!root.reloadPending)
                return;
            root.reloadPending = false;
            Quickshell.execDetached(["i3-msg", "-q", "reload"]);
        }
        onSaveFailed: err => {
            root.reloadPending = false;
            console.warn("X11Keybinds: can't write", root.bindsFile + ":", err);
        }
    }

    Connections {
        target: Config.keybindsLoader
        function onLoaded() {
            root.refresh();
        }
        function onFileChanged() {
            root.refresh();
        }
        function onAdapterUpdated() {
            root.refresh();
        }
    }

    onEnabledChanged: refresh()
    Component.onCompleted: refresh()
}
