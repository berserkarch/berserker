pragma Singleton

import QtQuick
import QtQml
import Quickshell
import Quickshell.Io
import qs.modules.services
import qs.modules.globals
import qs.config
import "PresetSync.js" as PresetSync

Singleton {
    id: root

    // Available presets
    property var presets: []

    property string activePreset: ""

    // Config directory paths
    readonly property string configDir: Platform.configHome + "/berserker"
    readonly property string presetsDir: configDir + "/presets"
    readonly property string assetsPresetsDir: Qt.resolvedUrl("../../assets/presets").toString().replace("file://", "")
    readonly property string activePresetFile: presetsDir + "/active_preset"
    readonly property string liveDir: configDir + "/config"
    // The config as the active preset was last applied or saved (see PresetSync.js)
    readonly property string baseDir: Platform.stateHome + "/berserker/preset-base"

    // Files to exclude from presets (never saved, loaded, or shown). Older
    // presets still hold ai.json and overview.json.
    readonly property var excludedFiles: ["system.json", "ai.json", "overview.json", "prefix.json", "weather.json"]

    // Signal when presets change
    signal presetsUpdated()

    // Scan presets directory
    function scanPresets() {
        scanProcess.running = true
        readActivePresetProcess.running = true
    }

    // Check if a preset name is taken by an official preset
    function isOfficialName(name) {
        return presets.some(p => p.name === name && p.isOfficial)
    }

    // ---- one job at a time ----
    // Applying, saving, renaming and the automatic sync all touch the same
    // files, so they run one after the other. A job calls done() at its end.

    property var jobs: []
    property bool busy: false

    function enqueue(job) {
        root.jobs.push(job);
        root.runNext();
    }

    function runNext() {
        if (root.busy || root.jobs.length === 0)
            return;
        root.busy = true;
        const job = root.jobs.shift();
        job(() => {
            root.busy = false;
            Qt.callLater(root.runNext);
        });
    }

    function notify(summary, body, critical) {
        Notifications.notifyInternal({summary: summary, body: body, appName: "Presets", urgency: critical ? "critical" : "normal"});
    }

    // ---- files ----

    // Prints every file as <0x1e><key><newline><content>, then an end mark.
    readonly property string readScript: `
live=$1 base=$2 preset=$3; shift 3
f() { printf '\\036%s\\n' "$1"; cat -- "$2" 2>/dev/null; }
f name "$base/name"
for m; do
    f "live/$m" "$live/$m.json"
    f "base/$m" "$base/$m.json"
    [ -n "$preset" ] && f "preset/$m" "$preset/$m.json"
done
printf '\\036end\\n'`

    // <live dir>, then <path> <content> pairs. Live files are written in
    // place, as the running config watches them; the others are replaced whole.
    readonly property string writeScript: `
live=$1; shift
while [ $# -ge 2 ]; do
    mkdir -p -- "\${1%/*}" || exit 1
    case $1 in
    "$live"/*) printf '%s\\n' "$2" > "$1" || exit 1 ;;
    *) printf '%s\\n' "$2" > "$1.new" && mv -f -- "$1.new" "$1" || exit 1 ;;
    esac
    shift 2
done`

    Process {
        id: readProc
        property var callback: null
        property bool hasExited: false
        property var output: null

        // The output and the exit come in either order, and the next read
        // can only start after both.
        function finish() {
            if (!hasExited || output === null)
                return;
            const cb = callback;
            const files = root.parseFiles(output);
            callback = null;
            if (cb)
                Qt.callLater(() => cb(files));
        }

        stdout: StdioCollector {
            onStreamFinished: {
                readProc.output = this.text;
                readProc.finish();
            }
        }
        onExited: {
            readProc.hasExited = true;
            readProc.finish();
        }
    }

    // Calls back with { live, base, preset }, or null if the live config
    // couldn't be read (nothing must be decided on a half-written file).
    function readFiles(presetPath, callback) {
        readProc.callback = callback;
        readProc.hasExited = false;
        readProc.output = null;
        readProc.command = ["sh", "-c", root.readScript, "sh", root.liveDir, root.baseDir, presetPath].concat(PresetSync.MODULES);
        readProc.running = true;
    }

    function parseFiles(text) {
        const out = {live: {}, base: {}, preset: {}};
        let baseName = null;
        let complete = false;
        let baseOk = true;
        for (const part of text.split("\x1e")) {
            const eol = part.indexOf("\n");
            if (eol === -1)
                continue;
            const key = part.slice(0, eol);
            const content = part.slice(eol + 1);
            if (key === "end") {
                complete = true;
            } else if (key === "name") {
                // Always written with a newline: no content means no file
                if (content !== "")
                    baseName = content.replace(/\n$/, "");
            } else if (content.trim() !== "") {
                const [group, module] = key.split("/");
                try {
                    out[group][module] = JSON.parse(content);
                } catch (e) {
                    console.warn("PresetsService: invalid JSON in", key);
                    if (group === "live")
                        return null;
                    if (group === "base")
                        baseOk = false;
                }
            } else if (key.startsWith("live/")) {
                return null;
            }
        }
        if (!complete)
            return null;
        out.base = baseName !== null && baseOk && Object.keys(out.base).length === PresetSync.MODULES.length
            ? {name: baseName, files: out.base} : null;
        return out;
    }

    Process {
        id: writeProc
        property var callback: null
        onExited: code => {
            const cb = writeProc.callback;
            writeProc.callback = null;
            if (cb)
                Qt.callLater(() => cb(code === 0));
        }
    }

    // pairs: [path, content, path, content, ...]
    function writeFiles(pairs, callback) {
        writeProc.callback = callback;
        writeProc.command = ["sh", "-c", root.writeScript, "sh", root.liveDir].concat(pairs);
        writeProc.running = true;
    }

    function modulePairs(dir, files, modules) {
        const pairs = [];
        for (const m of modules)
            pairs.push(dir + "/" + m + ".json", JSON.stringify(files[m], null, 2));
        return pairs;
    }

    // Runs `pairs`, then remembers `files` as the base of preset `name` and
    // makes it active. The base has no valid name until everything is
    // written, so a write that is cut short is never mistaken for an edit.
    function commit(name, files, pairs, callback) {
        const all = [root.baseDir + "/name", "/"]
            .concat(pairs, root.modulePairs(root.baseDir, files, PresetSync.MODULES),
                [root.activePresetFile, name, root.baseDir + "/name", name]);
        root.writeFiles(all, ok => {
            if (ok)
                root.activePreset = name;
            callback(ok);
        });
    }

    function userInfo() {
        return JSON.stringify({author: "User", authorUrl: ""}, null, 4);
    }

    // ---- keeping presets and the live config in step ----
    // The first change on a shipped preset becomes a preset of the user's;
    // later changes are saved into it. Shipped presets are never written to,
    // and their updates reach users who are on them.

    property bool scanned: false
    property bool activeRead: false
    // The first check after the shell starts also looks for package updates
    property bool starting: true
    readonly property bool ready: root.scanned && root.activeRead && Config.initialLoadComplete

    onReadyChanged: if (root.ready) syncTimer.restart()

    Connections {
        target: Config
        function onPresetModuleChanged() {
            if (root.ready)
                syncTimer.restart();
        }
    }

    Timer {
        id: syncTimer
        // At startup, let the first-run copies and validation finish
        interval: root.starting ? 3000 : 800
        onTriggered: root.enqueue(done => root.sync(() => done()))
    }

    // Calls back with false only if the user's changes couldn't be saved.
    function sync(callback) {
        if (!root.ready) {
            callback(true);
            return;
        }
        const find = name => root.presets.find(p => p.name === name);
        const known = find(root.activePreset);
        const fallback = find(PresetSync.DEFAULT_PRESET);
        // Without an active preset: the default one's files, in case this is
        // the first run. One that isn't in the list may only be missing from
        // a scan that ran while it was created, so look for its folder.
        const path = known ? known.path : root.activePreset !== "" ? root.presetsDir + "/" + root.activePreset : fallback ? fallback.path : "";
        root.readFiles(path, files => {
            if (!files) {
                callback(true);
                return;
            }
            // An empty name with a base: the active preset was deleted
            const firstRun = root.activePreset === "" && !(files.base && files.base.name === "");
            const active = firstRun ? PresetSync.DEFAULT_PRESET : root.activePreset;
            const unlisted = !known && !firstRun && root.activePreset !== "" && Object.keys(files.preset).length > 0;
            const preset = firstRun ? fallback : unlisted ? {path: path, isOfficial: false} : known;
            const plan = PresetSync.decide({
                active: active,
                preset: preset ? {official: preset.isOfficial, files: files.preset} : null,
                base: files.base,
                live: files.live,
                starting: root.starting
            }, Config.normalizePresetModule);
            root.starting = false;

            const failed = () => {
                console.warn("PresetsService: could not write the preset files");
                root.notify(I18n.t("presets.error"), I18n.t("presets.autosave_failed"), true);
                callback(false);
            };
            switch (plan.action) {
            case "record":
                root.commit(active, plan.live, [], ok => callback(ok));
                return;
            case "fork": {
                const name = PresetSync.customName(active, root.presets.map(p => p.name));
                const dir = root.presetsDir + "/" + name;
                const pairs = root.modulePairs(dir, plan.live, PresetSync.MODULES).concat([dir + "/info.json", root.userInfo()]);
                root.commit(name, plan.live, pairs, ok => {
                    if (!ok) {
                        failed();
                        return;
                    }
                    root.notify(I18n.t("presets.custom_created"), I18n.t("presets.custom_created_desc", name));
                    // Known right away, so the next change is saved into it
                    root.presets = root.presets.concat([{
                        name: name, path: dir, isOfficial: false,
                        configFiles: PresetSync.MODULES.map(m => m + ".js"),
                        author: "User", authorUrl: ""
                    }]);
                    root.presetsUpdated();
                    callback(true);
                });
                return;
            }
            case "save":
                root.commit(active, plan.live, root.modulePairs(preset.path, plan.live, plan.modules), ok => {
                    if (!ok) {
                        failed();
                        return;
                    }
                    callback(true);
                });
                return;
            case "update":
                root.commit(active, plan.files, root.modulePairs(root.liveDir, plan.files, plan.modules), ok => {
                    if (ok && !firstRun)
                        root.notify(I18n.t("presets.updated"), I18n.t("presets.updated_desc", active));
                    callback(ok);
                });
                return;
            default:
                callback(true);
            }
        });
    }

    // ---- actions ----

    // Apply a preset by name
    function loadPreset(presetName: string) {
        if (!presets.some(p => p.name === presetName)) {
            console.warn("Preset not found in list:", presetName)
            return
        }
        root.enqueue(done => {
            const failed = () => {
                console.warn("Failed to load preset:", presetName);
                root.notify("Error", `Failed to load preset "${presetName}".`, true);
                done();
            };
            // First keep any change that isn't in a preset yet
            root.sync(saved => {
                const preset = root.presets.find(p => p.name === presetName);
                if (!saved || !preset) {
                    failed();
                    return;
                }
                root.readFiles(preset.path, files => {
                    if (!files || Object.keys(files.preset).length === 0) {
                        failed();
                        return;
                    }
                    const live = PresetSync.normalizeAll(files.live, Config.normalizePresetModule);
                    const next = PresetSync.applied(files.preset, live, Config.normalizePresetModule, false);
                    const changed = PresetSync.changedModules(next, live, false);
                    root.commit(presetName, next, root.modulePairs(root.liveDir, next, changed), ok => {
                        if (!ok) {
                            failed();
                            return;
                        }
                        root.notify("Preset Loaded", `Preset "${presetName}" loaded successfully.`);
                        done();
                    });
                });
            });
        });
    }

    function moduleNames(configFiles) {
        return PresetSync.MODULES.filter(m => configFiles.some(f => f.replace(/\.js(on)?$/, "") === m));
    }

    // Save the current config as a new preset, and switch to it if it holds
    // the whole config
    function savePreset(presetName: string, configFiles: var) {
        if (!PresetSync.validName(presetName)) {
            root.notify("Error", `"${presetName}" can't be used as a preset name.`, true);
            return
        }
        if (presets.some(p => p.name === presetName)) {
            root.notify("Error", `A preset named "${presetName}" already exists.`, true);
            return
        }
        const modules = root.moduleNames(configFiles);
        if (modules.length === 0) {
            console.warn("No config files selected for preset")
            return
        }
        root.enqueue(done => root.readFiles("", files => {
            const finish = ok => {
                if (ok)
                    root.notify("Preset Saved", `Preset "${presetName}" saved successfully.`);
                else
                    root.notify("Error", `Failed to save preset "${presetName}".`, true);
                scanProcess.running = true;
                done();
            };
            if (!files) {
                finish(false);
                return;
            }
            const live = PresetSync.normalizeAll(files.live, Config.normalizePresetModule);
            const dir = root.presetsDir + "/" + presetName;
            const pairs = root.modulePairs(dir, live, modules).concat([dir + "/info.json", root.userInfo()]);
            if (modules.length < PresetSync.MODULES.length) {
                root.writeFiles(pairs, finish);
                return;
            }
            root.commit(presetName, live, pairs, ok => {
                if (ok)
                    root.presets = root.presets.concat([{
                        name: presetName, path: dir, isOfficial: false,
                        configFiles: modules.map(m => m + ".js"),
                        author: "User", authorUrl: ""
                    }]);
                finish(ok);
            });
        }));
    }

    // Scan presets process
    Process {
        id: scanProcess
        // Find all JSON files in subdirectories of presetsDir (depth 2) and assetsPresetsDir
        // Exclude info.json and all excludedFiles from the file list
        // Then, read info.json files content using grep
        command: ["sh", "-c", "find '" + presetsDir + "' '" + assetsPresetsDir + "' -mindepth 2 -maxdepth 2 -name '*.json' -not -name 'info.json' -not -name 'system.json' -not -name 'ai.json' -not -name 'prefix.json' -not -name 'weather.json'; echo '---METADATA---'; find '" + presetsDir + "' '" + assetsPresetsDir + "' -mindepth 2 -maxdepth 2 -name 'info.json' -exec grep -H . {} +"]
        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split('\n');
                const presetsMap = {}
                const metadataMap = {} // key: presetPath, value: json string builder

                let processingMetadata = false;

                for (const line of lines) {
                    if (line === '---METADATA---') {
                        processingMetadata = true;
                        continue;
                    }

                    if (!processingMetadata) {
                        if (line.length === 0) continue;
                        
                        // Config file path
                        const parts = line.split('/')
                        const configName = parts.pop() // remove config.json, parts is now the folder path
                        
                        // The path to the preset directory
                        const presetPath = parts.join('/')
                        const presetName = parts[parts.length - 1]
                        
                        // Determine if official based on path prefix
                        const isOfficial = line.startsWith(root.assetsPresetsDir)

                        // Use presetPath as key to ensure uniqueness per preset folder
                        const key = presetPath

                        if (!presetsMap[key]) {
                            presetsMap[key] = {
                                name: presetName,
                                path: presetPath,
                                isOfficial: isOfficial,
                                configFiles: [],
                                author: "Unknown",
                                authorUrl: ""
                            }
                        }
                        
                        // Convert .json to .js for UI display
                        presetsMap[key].configFiles.push(configName.replace('.json', '.js'))
                    } else {
                        // Metadata line: path/to/info.json: content
                        const idx = line.indexOf(':');
                        if (idx !== -1) {
                            const filePath = line.substring(0, idx);
                            const content = line.substring(idx + 1);
                            
                            // Extract preset path from file path (remove /info.json)
                            const parts = filePath.split('/');
                            parts.pop(); // remove info.json
                            const presetPath = parts.join('/');
                            
                            if (!metadataMap[presetPath]) {
                                metadataMap[presetPath] = "";
                            }
                            metadataMap[presetPath] += content + "\n";
                        }
                    }
                }

                // Process metadata
                for (const key in metadataMap) {
                     if (presetsMap[key]) {
                         try {
                             const info = JSON.parse(metadataMap[key]);
                             if (info.author) presetsMap[key].author = info.author;
                             if (info.authorUrl) presetsMap[key].authorUrl = info.authorUrl;
                         } catch (e) {
                             console.warn("Failed to parse metadata for preset:", key, e);
                         }
                     }
                }

                // Convert map to array
                const newPresets = Object.values(presetsMap)
                // Sort: Official first (alphabetical), then Custom (alphabetical)
                newPresets.sort((a, b) => {
                    if (a.isOfficial && !b.isOfficial) return -1;
                    if (!a.isOfficial && b.isOfficial) return 1;
                    return a.name.localeCompare(b.name);
                })

                root.presets = newPresets
                root.scanned = true
                root.presetsUpdated()
            }
        }
        
        onExited: function(exitCode) {
             if (exitCode !== 0) {
                // If find fails, it might be empty or error.
                // We keep existing presets or clear if needed.
                // Usually find returns 0 even if empty.
             }
        }
    }

    // Rename a preset
    function renamePreset(oldName: string, newName: string) {
        if (oldName === "" || newName === "" || oldName === newName) {
            console.warn("Invalid rename parameters")
            return
        }

        const preset = presets.find(p => p.name === oldName)
        if (preset && preset.isOfficial) {
             console.warn("Cannot rename official preset")
             return
        }

        if (!PresetSync.validName(newName) || presets.some(p => p.name === newName)) {
            root.notify("Error", `Cannot rename to "${newName}": the name is taken or can't be used.`, true);
            return
        }

        root.enqueue(done => root.runCommand(["mv", "-T", "--", presetsDir + "/" + oldName, presetsDir + "/" + newName], ok => {
            const finish = () => {
                root.notify(ok ? "Preset Renamed" : "Error", ok ? `Preset renamed to "${newName}".` : "Failed to rename preset.", !ok);
                scanProcess.running = true;
                done();
            };
            if (!ok) {
                finish();
                return;
            }
            root.presets = root.presets.map(p => p.name === oldName && !p.isOfficial
                ? Object.assign({}, p, {name: newName, path: root.presetsDir + "/" + newName}) : p);
            if (root.activePreset !== oldName) {
                finish();
                return;
            }
            root.activePreset = newName;
            root.writeFiles([root.activePresetFile, newName, root.baseDir + "/name", newName], finish);
        }));
    }

    // Save the current config into an existing preset
    function updatePreset(presetName: string, configFiles: var) {
        const modules = root.moduleNames(configFiles);
        const preset = presets.find(p => p.name === presetName)
        if (!preset || modules.length === 0) {
            console.warn("Invalid update parameters")
            return
        }
        if (preset.isOfficial) {
            console.log("Updating official preset - creating custom copy")
            savePreset(PresetSync.customName(presetName, presets.map(p => p.name)), configFiles)
            return
        }

        root.enqueue(done => root.readFiles("", files => {
            const finish = ok => {
                root.notify(ok ? "Preset Updated" : "Error", ok ? `Preset "${presetName}" updated successfully.` : `Failed to update preset "${presetName}".`, !ok);
                scanProcess.running = true;
                done();
            };
            if (!files) {
                finish(false);
                return;
            }
            const live = PresetSync.normalizeAll(files.live, Config.normalizePresetModule);
            root.writeFiles(root.modulePairs(preset.path, live, modules), finish);
        }));
    }

    // Delete a preset
    function deletePreset(presetName: string) {
        const preset = presets.find(p => p.name === presetName)
        if (!preset || preset.isOfficial || !PresetSync.validName(presetName)) {
            console.warn("Cannot delete preset:", presetName)
            return
        }

        root.enqueue(done => root.runCommand(["rm", "-rf", "--", presetsDir + "/" + presetName], ok => {
            const finish = () => {
                root.notify(ok ? "Preset Deleted" : "Error", ok ? `Preset "${presetName}" deleted.` : `Failed to delete preset "${presetName}".`, !ok);
                scanProcess.running = true;
                done();
            };
            if (!ok) {
                finish();
                return;
            }
            root.presets = root.presets.filter(p => p.isOfficial || p.name !== presetName);
            if (root.activePreset !== presetName) {
                finish();
                return;
            }
            // The look stays; the next change starts a new preset
            root.readFiles("", files => {
                if (!files) {
                    finish();
                    return;
                }
                const live = PresetSync.normalizeAll(files.live, Config.normalizePresetModule);
                root.commit("", live, [], finish);
            });
        }));
    }

    Process {
        id: commandProc
        property var callback: null
        onExited: code => {
            const cb = commandProc.callback;
            commandProc.callback = null;
            if (cb)
                Qt.callLater(() => cb(code === 0));
        }
    }

    function runCommand(argv, callback) {
        commandProc.callback = callback;
        commandProc.command = argv;
        commandProc.running = true;
    }

    // Read active preset process
    Process {
        id: readActivePresetProcess
        command: ["cat", activePresetFile]
        running: false
        
        stdout: StdioCollector {
            onStreamFinished: {
                root.activePreset = text.trim()
                root.activeRead = true
            }
        }
    }

    // Directory watcher for the main presets directory (detects new/deleted presets)
    FileView {
        path: presetsDir
        watchChanges: true
        printErrors: false

        onFileChanged: {
            console.log("Presets directory changed, rescanning...")
            scanProcess.running = true
        }
    }

    // Watch individual preset directories for content changes (added/removed files inside a preset)
    Instantiator {
        model: root.presets
        delegate: FileView {
            required property var modelData
            path: modelData.path
            watchChanges: true
            printErrors: false
            onFileChanged: {
                console.log("Preset modified (content change):", modelData.name)
                // Use a debouncer or simple timer to avoid spamming scans if multiple files change
                scanProcess.running = true
            }
        }
    }
    
    // Init process (create directory)
    Process {
        id: initProcess
        command: ["mkdir", "-p", presetsDir]
        running: false
        onExited: function(exitCode) {
            if (exitCode === 0) {
                root.scanPresets()
            }
        }
    }

    property bool _initialized: false

    function initialize() {
        if (_initialized) return;
        _initialized = true;
        console.log("PresetsService created, presetsDir:", presetsDir)
        initProcess.running = true
    }
}
