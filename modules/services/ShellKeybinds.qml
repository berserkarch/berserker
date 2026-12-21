pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.modules.globals
import "../../config/KeybindActions.js" as KeybindActions

// Shell keybinds on i3, Hyprland and XFCE.
//
// The shell's own binds from binds.json (Berserker UI, media, audio,
// brightness, lock, user commands) are written as a config file that the
// window manager's config includes, then the window manager is reloaded:
// an i3 config file on i3, a Lua file (hl.bind calls) on Hyprland. Window
// and workspace binds stay in the window manager's own config.
//
// A key the window manager's config already binds is left out (its bind
// wins) and listed in `skipped` for the Binds panel: i3 treats a key bound
// twice as a config error, and Hyprland would run both binds. i3's binds
// come from its config (i3-msg get_config), Hyprland's from `hyprctl binds`.
//
// XFCE has no config file to include: each bind is an xfconf entry
// `/commands/custom/<accel>` in xfce4-keyboard-shortcuts, which xfsettingsd
// applies at once. Entries Berserker writes run `sh -c '<cmd>' berserker-bind`;
// that last word marks them as ours, so only those are ever changed or
// removed. Keys xfwm4 or the user already bind there are left out.
Singleton {
    id: root

    readonly property bool hyprland: Platform.isHyprland
    readonly property bool xfce: Platform.isXfce
    readonly property bool enabled: (Platform.isX11 && X11Wm.isI3) || root.hyprland || root.xfce
    readonly property string wmName: root.hyprland ? "Hyprland" : root.xfce ? "XFCE" : "i3"
    readonly property string bindsFile: Platform.configHome + "/berserker/" + (root.hyprland ? "hyprland.lua" : "i3-binds.conf")
    // pcall: a missing or broken file never stops Hyprland's config loading
    readonly property string includeLine: root.hyprland ? "pcall(dofile, \"" + root.bindsFile + "\")" : "include " + root.bindsFile
    // Hyprland: binds we wrote carry this description prefix
    readonly property string descPrefix: "[Berserker] "
    // Hyprland: the look from Settings > Compositor, an hl.config(...) call
    // built by CompositorConfig. Written after the binds; the edition's VM
    // fixes (blur and shadows off in a VM) are kept on top of it.
    property string hyprlandLook: ""
    onHyprlandLookChanged: root.refresh()

    // Whether the i3 config includes bindsFile (else binds can't apply);
    // always on XFCE, where the binds go straight into xfconf
    property bool included: root.xfce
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
            return root.hyprland ? {lua: 'hl.dsp.dpms({ action = "off" })'} : {cmd: "sleep 0.5; xset dpms force off"};
        if (a === "berserkerctl monitor set-dpms 0 1")
            return root.hyprland ? {lua: 'hl.dsp.dpms({ action = "on" })'} : {cmd: "xset dpms force on"};
        if (a.startsWith("berserkerctl ") || a.startsWith("berserker "))
            return {error: "no " + root.wmName + " equivalent for \"" + a + "\""};
        if (a === "")
            return {error: "empty command"};
        return {cmd: a};
    }

    // Lua string literal: quotes, backslashes and control characters escaped
    function luaString(value) {
        return "\"" + String(value).replace(/[\\"]/g, c => "\\" + c).replace(/[\x00-\x1f\x7f]/g, c => "\\" + String(c.charCodeAt(0)).padStart(3, "0")) + "\"";
    }

    // Hyprland: keys with " + " between modifiers and key, as hl.bind takes
    // them; the id is modmask|key, as `hyprctl binds` reports binds.
    readonly property var hyprModMap: ({"Mod4": "SUPER", "Ctrl": "CTRL", "Mod1": "ALT", "Shift": "SHIFT"})
    readonly property var hyprModMask: ({"SUPER": 64, "CTRL": 4, "ALT": 8, "SHIFT": 1})

    function hyprKey(k) {
        const mods = k.mods.map(m => root.hyprModMap[m]);
        const mask = mods.reduce((sum, m) => sum + root.hyprModMask[m], 0);
        return {combo: mods.concat([k.key]).join(" + "), id: mask + "|" + String(k.key).toLowerCase(), release: k.release};
    }

    // XFCE: marker word after the sh -c script of every entry we write
    readonly property string xfceMarker: "berserker-bind"
    readonly property string xfceChannel: "xfce4-keyboard-shortcuts"
    readonly property var xfceModNames: ({"Mod4": "<Super>", "Ctrl": "<Primary>", "Mod1": "<Alt>", "Shift": "<Shift>"})
    // GTK accelerator modifier names -> the i3 names comboId uses
    readonly property var xfceModParse: ({"super": "Mod4", "mod4": "Mod4", "primary": "Ctrl", "control": "Ctrl", "ctrl": "Ctrl", "alt": "Mod1", "mod1": "Mod1", "shift": "Shift"})

    // XFCE: the key xcape sends for a lone tap of a modifier. XF86Launch5-9
    // are in every evdev keymap and on almost no keyboard.
    readonly property var xfceTapKeys: ({
            "Super_L": "XF86Launch5",
            "Super_R": "XF86Launch6",
            "Alt_L": "XF86Launch7",
            "Alt_R": "XF86Launch8",
            "Control_L": "XF86Launch9"
        })
    // XFCE: xcape's -e mapping for the taps in use ("Super_L=XF86Launch5;...")
    property string xcapeMap: ""
    property bool xcapeFound: false
    onXcapeFoundChanged: root.refresh()

    Process {
        id: xcapeCheck
        running: root.xfce
        command: ["sh", "-c", "command -v xcape"]
        onExited: code => root.xcapeFound = code === 0
    }

    // Runs while a tap is bound; restarted when the mapping changes
    // (command first, then running, so the old command never starts)
    Process {
        id: xcapeProc
    }
    onXcapeMapChanged: {
        xcapeProc.running = false;
        if (!root.xfce || root.xcapeMap === "")
            return;
        // -d keeps xcape in the foreground, tied to the shell
        xcapeProc.command = Platform.tiedToShell(["sh", "-c", 'exec xcape -d -e "$1" >/dev/null 2>&1', "sh", root.xcapeMap]);
        Qt.callLater(() => xcapeProc.running = true);
    }

    // XFCE: GTK accelerator ("<Primary><Alt>l", "Super_L") for a key
    function xfceKey(k) {
        const order = ["Ctrl", "Mod1", "Shift", "Mod4"];
        // a modifier tap (release) is the bare keysym, e.g. Super_L
        const mods = k.release ? [] : k.mods.slice().sort((a, b) => order.indexOf(a) - order.indexOf(b));
        return {combo: mods.map(m => root.xfceModNames[m]).join("") + k.key, id: k.id, mods: k.mods, key: k.key};
    }

    // XFCE: the command xfsettingsd runs (it splits it like a shell, but
    // doesn't run a shell: wrap it so `;` and quotes work)
    function xfceCommand(commands) {
        return "sh -c " + root.shellQuote(commands.join("; ")) + " " + root.xfceMarker;
    }

    // XFCE: `xfconf-query -l -v` lines -> { bound: id -> where, ours: accel -> command }
    function parseXfceBinds(text) {
        const bound = {};
        const ours = {};
        for (const line of String(text).split("\n")) {
            const m = line.match(/^\/(commands|xfwm4)\/custom\/(\S+)\s*(.*)$/);
            if (!m || m[2] === "override" || m[2].indexOf("/") !== -1)
                continue;
            const accel = m[2];
            const value = m[3].trim();
            if (m[1] === "commands" && value.endsWith(" " + root.xfceMarker)) {
                ours[accel] = value;
                continue;
            }
            const mods = [];
            const re = /<([^>]+)>/g;
            let mm;
            while ((mm = re.exec(accel)) !== null) {
                const mod = root.xfceModParse[mm[1].toLowerCase()];
                if (mod)
                    mods.push(mod);
            }
            const key = accel.replace(/<[^>]+>/g, "");
            if (key === "")
                continue;
            bound[root.comboId(mods, key)] = (m[1] === "xfwm4" ? "xfwm4's shortcuts (" : "XFCE's keyboard shortcuts (") + (value || accel) + ")";
        }
        // xfce4-power-manager grabs the brightness keys itself unless told not to
        if (/^--XFPM-BRIGHTNESS-- true\s*$/m.test(String(text))) {
            for (const key of ["XF86MonBrightnessUp", "XF86MonBrightnessDown"])
                bound[root.comboId([], key)] = "xfce4-power-manager (handle-brightness-keys)";
        }
        return {bound: bound, ours: ours};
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
            return {error: "mouse and switch binds aren't supported on " + root.wmName};
        const modKey = root.modifierKeys[rawKey.toUpperCase()];
        // XFCE: a bare modifier shortcut (Super_L) grabs the key, and
        // xfwm4's own Super+<key> shortcuts stop working (seen on 4.20).
        // xcape turns a lone tap of it into a spare key instead, which the
        // shortcut is bound to (xfceTapKeys).
        if (modKey && root.xfce) {
            const proxy = root.xfceTapKeys[modKey[0]];
            if (!proxy)
                return {error: "a tap of " + modKey[0] + " can't be bound on XFCE"};
            if (!root.xcapeFound)
                return {error: "a tap of " + modKey[0] + " needs xcape on XFCE"};
            for (const mod of (keyObj.modifiers ?? [])) {
                if (root.modMap[String(mod).toUpperCase()] !== modKey[1])
                    return {error: "a modifier key with other modifiers isn't supported on " + root.wmName};
            }
            return {combo: proxy, id: root.comboId([], proxy), mods: [], key: proxy, tap: modKey[0]};
        }
        if (modKey) {
            // Tap of the modifier itself; other modifiers held can't apply
            for (const mod of (keyObj.modifiers ?? [])) {
                if (root.modMap[String(mod).toUpperCase()] !== modKey[1])
                    return {error: "a modifier key with other modifiers isn't supported on " + root.wmName};
            }
            const tap = {combo: modKey[0], id: root.comboId([], modKey[0]), release: true, mods: [modKey[1]], key: modKey[0]};
            return root.hyprland ? root.hyprKey(tap) : root.xfce ? root.xfceKey(tap) : tap;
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
        const result = {combo: combo, id: root.comboId(mods, key), mods: mods, key: key};
        return root.hyprland ? root.hyprKey(result) : root.xfce ? root.xfceKey(result) : result;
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

    // Hyprland's binds from `hyprctl binds -j`, minus ours: id -> where
    function parseHyprBinds(list) {
        const bound = {};
        for (const b of (Array.isArray(list) ? list : [])) {
            const desc = String(b.description || "");
            if (desc.startsWith(root.descPrefix) || b.mouse || String(b.submap || "") !== "")
                continue;
            bound[Number(b.modmask || 0) + "|" + String(b.key || "").toLowerCase()] = desc ? "the Hyprland config (" + desc + ")" : "the Hyprland config";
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

    function generate(wmBound) {
        const comment = root.hyprland ? "-- " : "# ";
        const lines = [comment + "Generated by Berserker from binds.json. Don't edit: change", comment + "shortcuts in Berserker's Settings > Binds instead.", ""];
        const skipped = [];
        const used = {};
        // XFCE: accel -> command, and xcape mappings for modifier taps
        const xfceBinds = {};
        const xfceTaps = [];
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
                    error = "no " + root.wmName + " equivalent";
                    continue;
                }
                if (resolved.flags.indexOf("m") !== -1) {
                    error = "mouse binds aren't supported on " + root.wmName;
                    continue;
                }
                const t = root.translateCommand(resolved.argument);
                if (t.error) {
                    error = t.error;
                    continue;
                }
                if (resolved.flags.indexOf("r") !== -1)
                    release = true;
                if (root.hyprland)
                    commands.push(t.lua || "hl.dsp.exec_cmd(" + root.luaString(t.cmd) + ")");
                else if (root.xfce)
                    commands.push(t.cmd);
                else
                    commands.push(root.i3Exec(t.cmd));
            }

            for (const keyObj of bind.keys) {
                const label = keyLabel(keyObj);
                if (commands.length === 0) {
                    skipped.push({name: bind.name, path: bind.path, keys: label, reason: error || "no " + root.wmName + " equivalent"});
                    continue;
                }
                const k = root.translateKey(keyObj);
                if (k.error) {
                    skipped.push({name: bind.name, path: bind.path, keys: label, reason: k.error});
                    continue;
                }
                if (wmBound[k.id]) {
                    skipped.push({name: bind.name, path: bind.path, keys: label, reason: "already bound in " + wmBound[k.id]});
                    continue;
                }
                if (used[k.id]) {
                    skipped.push({name: bind.name, path: bind.path, keys: label, reason: "same key as " + used[k.id]});
                    continue;
                }
                used[k.id] = bind.name || label;
                if (root.hyprland) {
                    const action = commands.length === 1 ? commands[0] : "function() " + commands.map(c => "hl.dispatch(" + c + ")").join(" ") + " end";
                    const opts = ["desc = " + root.luaString(root.descPrefix + (bind.name || label))];
                    if (release || k.release)
                        opts.push("release = true");
                    lines.push("hl.bind(" + root.luaString(k.combo) + ", " + action + ", { " + opts.join(", ") + " })");
                } else if (root.xfce) {
                    xfceBinds[k.combo] = root.xfceCommand(commands);
                    if (k.tap)
                        xfceTaps.push(k.tap + "=" + k.combo);
                } else {
                    lines.push("bindsym " + (release || k.release ? "--release " : "") + k.combo + " " + commands.join("; "));
                }
            }
        }

        if (root.hyprland && root.hyprlandLook !== "") {
            lines.push("");
            lines.push(comment + "Look, from Settings > Compositor");
            lines.push(root.hyprlandLook);
            lines.push(comment + "Keep the edition's VM fixes: blur and shadows make the pointer lag there");
            lines.push('do local ok, vm = pcall(require, "berserk.vm"); if ok and type(vm) == "table" and vm.lightweight then hl.config({ decoration = { blur = { enabled = false }, shadow = { enabled = false } } }) end end');
        }

        if (skipped.length > 0) {
            lines.push("");
            lines.push(comment + "Left out:");
            for (const s of skipped)
                lines.push(comment + "  " + (s.name ? s.name + " " : "") + "(" + s.keys + "): " + s.reason);
        }
        return {text: lines.join("\n") + "\n", skipped: skipped, xfce: xfceBinds, xcape: xfceTaps.join(";")};
    }

    // ---- applying ----

    Timer {
        id: applyTimer
        interval: 300
        onTriggered: {
            if (!root.enabled || !Config.keybindsLoader.loaded)
                return;
            if (root.hyprland)
                hyprReader.running = true;
            else if (root.xfce)
                xfceReader.running = true;
            else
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
                    console.warn("ShellKeybinds: can't read the i3 config:", e);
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

                root.applyResult(root.generate(root.parseI3Binds(others)));
            }
        }
    }

    // Hyprland: its binds, then the user's hyprland.lua and the edition's
    // defaults to look for the include line (on a first login our file
    // doesn't exist yet, so none of our binds show up even when it is
    // included)
    Process {
        id: hyprReader
        command: ["sh", "-c", 'hyprctl binds -j; echo; echo "--BERSERKER-SPLIT--"; cat "\${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland.lua" /usr/share/berserkarch/configs/hyprland/berserk/init.lua 2>/dev/null']
        stdout: StdioCollector {
            onStreamFinished: {
                const split = this.text.indexOf("--BERSERKER-SPLIT--");
                const bindsText = split < 0 ? this.text : this.text.slice(0, split);
                const userConfig = split < 0 ? "" : this.text.slice(split);
                let list = null;
                try {
                    list = JSON.parse(bindsText);
                } catch (e) {
                    console.warn("ShellKeybinds: can't read Hyprland's binds:", e);
                    return;
                }
                const ours = list.some(b => String(b.description || "").startsWith(root.descPrefix));
                root.included = ours || /berserker\/hyprland\.lua/.test(userConfig);
                root.applyResult(root.generate(root.parseHyprBinds(list)));
            }
        }
    }

    // XFCE: every shortcut set there, ours included
    Process {
        id: xfceReader
        // then whether xfce4-power-manager handles the brightness keys
        // (its default when unset)
        command: ["sh", "-c", 'xfconf-query -c "$1" -l -v; echo "--XFPM-BRIGHTNESS-- $(xfconf-query -c xfce4-power-manager -p /xfce4-power-manager/handle-brightness-keys 2>/dev/null || echo true)"', "sh", root.xfceChannel]
        stdout: StdioCollector {
            onStreamFinished: {
                const current = root.parseXfceBinds(this.text);
                const result = root.generate(current.bound);
                root.skipped = result.skipped;
                root.xcapeMap = result.xcape;
                // set <accel> <command> / rm <accel>, for xfceWriteScript
                const ops = [];
                for (const accel in result.xfce) {
                    if (current.ours[accel] !== result.xfce[accel])
                        ops.push("set", accel, result.xfce[accel]);
                }
                for (const accel in current.ours) {
                    if (result.xfce[accel] === undefined)
                        ops.push("rm", accel);
                }
                if (ops.length === 0)
                    return;
                Quickshell.execDetached(["sh", "-c", root.xfceWriteScript, "sh", root.xfceChannel].concat(ops));
                root.written++;
            }
        }
    }

    readonly property string xfceWriteScript: `
ch="$1"; shift
while [ $# -gt 0 ]; do
    case "$1" in
    set) xfconf-query -c "$ch" -p "/commands/custom/$2" -n -t string -s "$3"; shift 3;;
    rm) xfconf-query -c "$ch" -p "/commands/custom/$2" -r; shift 2;;
    *) shift;;
    esac
done`

    // Writes the file if it changed; the window manager is reloaded once
    // it is on disk (bindsView.onSaved)
    function applyResult(result) {
        root.skipped = result.skipped;
        if (result.text === (bindsView.text() ?? ""))
            return;
        root.reloadPending = root.included;
        bindsView.setText(result.text);
        root.written++;
    }

    FileView {
        id: bindsView
        path: root.enabled && !root.xfce ? root.bindsFile : ""
        blockLoading: true
        atomicWrites: true
        printErrors: false
        onSaved: {
            if (!root.reloadPending)
                return;
            root.reloadPending = false;
            Quickshell.execDetached(root.hyprland ? ["hyprctl", "reload"] : ["i3-msg", "-q", "reload"]);
        }
        onSaveFailed: err => {
            root.reloadPending = false;
            console.warn("ShellKeybinds: can't write", root.bindsFile + ":", err);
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
