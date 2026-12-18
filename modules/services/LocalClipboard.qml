pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.globals

// Clipboard history for the standalone shell (X11, Hyprland), answering the
// clipboard.* calls the Go daemon served. The clipboard itself goes through
// the platform's tools: on X11 changes come from clipnotify (or a 1s poll
// when it is missing) and xclip reads and writes; on Hyprland wl-paste
// --watch, wl-paste and wl-copy. Content is stored as files named by hash;
// the item list is a JSON index.
Singleton {
    id: root

    readonly property bool enabled: Platform.standalone
    readonly property bool wayland: Platform.isHyprland
    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string dir: Platform.dataHome + "/berserker/x11-clipboard"
    readonly property int maxUnpinned: 50

    // Ordered list: pinned items first (in their order), then unpinned,
    // newest first. Item fields mirror the daemon's list rows.
    property var items: []
    property int nextId: 1
    property string lastToken: ""
    property bool loaded: false

    // Set by LocalBackend: delivers "clipboard.refresh" to subscribers.
    property var notify: null

    function changed() {
        root.save();
        if (root.notify)
            root.notify("clipboard.refresh", {ok: true});
    }

    // ---- persistence ----

    FileView {
        id: indexFile
        path: root.dir + "/index.json"
        blockLoading: true
        printErrors: false
        onLoaded: {
            try {
                const data = JSON.parse(indexFile.text() || "{}");
                root.items = Array.isArray(data.items) ? data.items : [];
                root.nextId = Number(data.nextId) || (root.items.length + 1);
            } catch (e) {
                console.warn("LocalClipboard: index.json is not valid JSON:", e);
            }
            root.loaded = true;
        }
        onLoadFailed: root.loaded = true
    }

    function save() {
        saveTimer.restart();
    }

    Timer {
        id: saveTimer
        interval: 300
        onTriggered: indexFile.setText(JSON.stringify({nextId: root.nextId, items: root.items}))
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

    function run(argv, done) {
        const proc = processComponent.createObject(root, {command: argv, done: done});
        proc.running = true;
    }

    // ---- watching ----

    Process {
        id: watcher
        running: root.enabled
        command: Platform.tiedToShell(root.wayland
            ? ["wl-paste", "--watch", "sh", "-c", "cat >/dev/null; echo change"]
            : ["sh", "-c", "if command -v clipnotify >/dev/null; then while clipnotify; do echo change; done; else while sleep 1; do echo change; done; fi"])
        stdout: SplitParser {
            onRead: _ => captureDebounce.restart()
        }
    }

    Timer {
        id: captureDebounce
        interval: 150
        onTriggered: root.capture()
    }

    property bool capturing: false
    property bool captureAgain: false

    // The clipboard tools behind captureScript: types offers the formats,
    // readas reads one, stamp is the owner's timestamp (X11 only) and peek
    // the start of the default format, to tell contents apart without it.
    readonly property string x11ClipTools: `
types() { timeout 2 xclip -selection clipboard -o -t TARGETS 2>/dev/null; }
readas() { timeout 4 xclip -selection clipboard -o -t "$1" 2>/dev/null; }
stamp() { timeout 2 xclip -selection clipboard -o -t TIMESTAMP 2>/dev/null | od -An -tx1 | tr -d " \\n"; }
peek() { timeout 2 xclip -selection clipboard -o 2>/dev/null | head -c 262144; }
`
    readonly property string waylandClipTools: `
types() { timeout 2 wl-paste -l 2>/dev/null; }
readas() { timeout 4 wl-paste -n -t "$1" 2>/dev/null; }
stamp() { :; }
peek() { timeout 2 wl-paste -n 2>/dev/null | head -c 262144; }
`

    // Reads the clipboard if it changed since lastToken and stores it.
    // Output lines: SAME | NONE | SKIP | EMPTY, or TOKEN/MIME/HASH/SIZE/
    // FILE/MIMES lines followed by "PREVIEW" and the text preview.
    readonly property string captureScript: (root.wayland ? root.waylandClipTools : root.x11ClipTools) + `
d="$1"; last="$2"
targets=$(types) || { echo NONE; exit 0; }
[ -n "$targets" ] || { echo NONE; exit 0; }
tok=$(stamp)
[ -z "$tok" ] && tok=$( { printf "%s" "$targets"; peek; } | md5sum | cut -c1-32)
[ "$tok" = "$last" ] && { echo SAME; exit 0; }
echo "TOKEN $tok"
has() { printf "%s\\n" "$targets" | grep -qx "$1"; }
has x-kde-passwordManagerHint && { echo SKIP; exit 0; }
if has text/uri-list; then mime=text/uri-list; target=text/uri-list
elif img=$(printf "%s\\n" "$targets" | grep -m1 "^image/"); then mime=$img; target=$img
elif has UTF8_STRING; then mime="text/plain;charset=utf-8"; target=UTF8_STRING
elif has "text/plain;charset=utf-8"; then mime="text/plain;charset=utf-8"; target=$mime
elif has STRING; then mime=text/plain; target=STRING
else echo NONE; exit 0; fi
mkdir -p "$d/data"; tmp="$d/data/.tmp.$$"
readas "$target" > "$tmp"
size=$(stat -c %s "$tmp" 2>/dev/null || echo 0)
[ "$size" -gt 0 ] || { rm -f "$tmp"; echo EMPTY; exit 0; }
hash=$(md5sum "$tmp" | cut -c1-32)
case "$mime" in image/png) ext=.png;; image/jpeg) ext=.jpg;; image/*) ext=".\${mime#image/}";; *) ext="";; esac
mv -f "$tmp" "$d/data/$hash$ext"
echo "MIME $mime"; echo "HASH $hash"; echo "SIZE $size"; echo "FILE $d/data/$hash$ext"
echo "MIMES $(printf "%s\\n" "$targets" | grep / | paste -sd "\\t")"
echo PREVIEW
case "$mime" in image/*) ;; *) head -c 4000 "$d/data/$hash$ext" | tr -d "\\r";; esac
`

    function capture() {
        if (!root.enabled)
            return;
        if (root.capturing) {
            root.captureAgain = true;
            return;
        }
        root.capturing = true;
        root.run(["sh", "-c", root.captureScript, "sh", root.dir, root.lastToken], (code, text) => {
            root.capturing = false;
            root.handleCapture(text);
            if (root.captureAgain) {
                root.captureAgain = false;
                captureDebounce.restart();
            }
        });
    }

    function handleCapture(text) {
        const previewAt = text.indexOf("\nPREVIEW\n");
        const head = previewAt >= 0 ? text.slice(0, previewAt) : text;
        const preview = previewAt >= 0 ? text.slice(previewAt + 9) : "";
        const fields = {};
        for (const line of head.split("\n")) {
            const sp = line.indexOf(" ");
            if (sp > 0)
                fields[line.slice(0, sp)] = line.slice(sp + 1);
        }
        if (fields.TOKEN)
            root.lastToken = fields.TOKEN;
        if (!fields.HASH)
            return;
        const isImage = fields.MIME.startsWith("image/");
        root.insert({
            mime_type: fields.MIME,
            content_hash: fields.HASH,
            size: Number(fields.SIZE) || 0,
            file: fields.FILE,
            is_image: isImage ? 1 : 0,
            preview: isImage ? "[Image]" : preview,
            mimes: (fields.MIMES || "").split("\t").filter(m => m)
        });
    }

    // New content goes to the top of the unpinned items; content that is
    // already pinned only refreshes its timestamp.
    function insert(entry) {
        const now = Date.now();
        const existing = root.items.find(i => i.content_hash === entry.content_hash);
        let next = root.items.slice();
        if (existing) {
            existing.updated_at = now;
            if (existing.pinned !== 1) {
                next = next.filter(i => i !== existing);
                next.splice(root.pinnedCount(next), 0, existing);
            }
        } else {
            entry.id = "c:" + root.nextId++;
            entry.pinned = 0;
            entry.alias = null;
            entry.created_at = now;
            entry.updated_at = now;
            next.splice(root.pinnedCount(next), 0, entry);
        }
        // Prune unpinned items beyond the limit.
        const pinned = next.filter(i => i.pinned === 1);
        const unpinned = next.filter(i => i.pinned !== 1);
        const dropped = unpinned.slice(root.maxUnpinned);
        root.items = pinned.concat(unpinned.slice(0, root.maxUnpinned));
        dropped.forEach(i => root.deleteFileIfUnused(i));
        root.changed();
    }

    function pinnedCount(list) {
        let n = 0;
        while (n < list.length && list[n].pinned === 1)
            n++;
        return n;
    }

    function find(id) {
        return root.items.find(i => i.id === id) || null;
    }

    function deleteFileIfUnused(item) {
        if (!item || !item.file)
            return;
        if (root.items.some(i => i.file === item.file))
            return;
        root.run(["rm", "-f", item.file], null);
    }

    function listRows() {
        const pinnedTotal = root.pinnedCount(root.items);
        return root.items.map((item, index) => ({
            id: item.id,
            mime_type: item.mime_type,
            preview: item.preview,
            is_image: item.is_image,
            content_hash: item.content_hash,
            size: item.size,
            pinned: item.pinned,
            display_index: item.pinned === 1 ? index : index - pinnedTotal,
            alias: item.alias,
            mimes: item.mimes,
            created_at: item.created_at,
            updated_at: item.updated_at
        }));
    }

    // Moves the item to newIndex within its own (pinned/unpinned) group.
    function reorder(id, newIndex) {
        const item = root.find(id);
        if (!item)
            return false;
        const pinned = root.items.filter(i => i.pinned === 1);
        const unpinned = root.items.filter(i => i.pinned !== 1);
        const group = item.pinned === 1 ? pinned : unpinned;
        group.splice(group.indexOf(item), 1);
        group.splice(Math.max(0, Math.min(newIndex, group.length)), 0, item);
        root.items = pinned.concat(unpinned);
        return true;
    }

    function x11Target(mime) {
        return (mime === "text/plain;charset=utf-8" || mime === "text/plain") ? "UTF8_STRING" : mime;
    }

    function setClipboardFile(path, mime) {
        if (root.wayland)
            root.run(["sh", "-c", 'wl-copy -t "$1" < "$2"', "sh", mime, path], null);
        else
            root.run(["xclip", "-selection", "clipboard", "-t", root.x11Target(mime), "-i", path], null);
    }

    // ---- calls ----

    function call(method, params, reply) {
        const item = params.id !== undefined ? root.find(params.id) : null;
        switch (method) {
        case "clipboard.list":
            reply(root.listRows(), undefined);
            return;
        case "clipboard.getContent":
            if (!item)
                return reply(null, "not found");
            if (item.is_image === 1)
                return reply({content: ""}, undefined);
            root.run(["cat", item.file], (code, text) => reply({content: text}, undefined));
            return;
        case "clipboard.imagePath":
            reply(item && item.is_image === 1 ? {path: item.file} : null, item ? undefined : "not found");
            return;
        case "clipboard.dataUrl": {
            if (!item)
                return reply(null, "not found");
            const mime = params.mime || item.mime_type;
            root.run(["base64", "-w0", item.file], (code, text) => reply(code === 0 ? {data_url: "data:" + mime + ";base64," + text.trim()} : null, code === 0 ? undefined : "read failed"));
            return;
        }
        case "clipboard.copy":
            if (!item)
                return reply(null, "not found");
            root.setClipboardFile(item.file, params.mime || item.mime_type);
            reply({ok: true}, undefined);
            return;
        case "clipboard.copyFile":
            root.setClipboardFile(params.path, params.mime || "image/png");
            reply({ok: true}, undefined);
            return;
        case "clipboard.delete":
            if (!item)
                return reply(null, "not found");
            root.items = root.items.filter(i => i !== item);
            root.deleteFileIfUnused(item);
            root.changed();
            reply({ok: true}, undefined);
            return;
        case "clipboard.clear": {
            const removed = root.items.filter(i => i.pinned !== 1);
            root.items = root.items.filter(i => i.pinned === 1);
            removed.forEach(i => root.deleteFileIfUnused(i));
            root.changed();
            reply({ok: true}, undefined);
            return;
        }
        case "clipboard.togglePin": {
            if (!item)
                return reply(null, "not found");
            const rest = root.items.filter(i => i !== item);
            item.pinned = item.pinned === 1 ? 0 : 1;
            // Newly pinned items go last among pinned; unpinned go on top.
            rest.splice(root.pinnedCount(rest), 0, item);
            root.items = rest;
            root.changed();
            reply({ok: true, pinned: item.pinned === 1}, undefined);
            return;
        }
        case "clipboard.setAlias":
            if (!item)
                return reply(null, "not found");
            item.alias = params.alias || null;
            root.items = root.items.slice();
            root.changed();
            reply({ok: true}, undefined);
            return;
        case "clipboard.reorder":
            if (!root.reorder(params.id, Number(params.new_index)))
                return reply(null, "not found");
            root.changed();
            reply({ok: true}, undefined);
            return;
        case "clipboard.swap": {
            const a = root.find(params.id1);
            const b = root.find(params.id2);
            if (!a || !b || a.pinned !== b.pinned)
                return reply(null, "cannot swap");
            const next = root.items.slice();
            const ia = next.indexOf(a);
            const ib = next.indexOf(b);
            next[ia] = b;
            next[ib] = a;
            root.items = next;
            root.changed();
            reply({ok: true}, undefined);
            return;
        }
        case "clipboard.emojiType":
            // Copy, then type into the window that regains focus once the
            // launcher closes.
            Quickshell.execDetached(["sh", "-c", root.wayland
                ? 'printf "%s" "$1" | wl-copy; sleep 0.25; wtype -- "$1"'
                : 'printf "%s" "$1" | xclip -selection clipboard; sleep 0.25; xdotool type --clearmodifiers -- "$1"', "sh", String(params.emoji || "")]);
            reply({ok: true}, undefined);
            return;
        case "clipboard.setTmpMode":
            reply({ok: true}, undefined);
            return;
        case "clipboard.liveMimes":
            root.run(["sh", "-c", (root.wayland ? "timeout 2 wl-paste -l" : "timeout 2 xclip -selection clipboard -o -t TARGETS") + " 2>/dev/null | grep /"], (code, text) => reply({mimes: text.split("\n").filter(m => m)}, undefined));
            return;
        case "clipboard.liveContent":
            root.run(root.wayland
                ? ["timeout", "2", "wl-paste", "-n", "-t", params.mime || "text/plain"]
                : ["timeout", "2", "xclip", "-selection", "clipboard", "-o", "-t", root.x11Target(params.mime || "text/plain")], (code, text) => reply(code === 0 ? {content: text} : null, code === 0 ? undefined : "no clipboard selection"));
            return;
        default:
            reply(null, "not available in the standalone shell: " + method);
        }
    }
}
