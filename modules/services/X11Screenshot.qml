pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.globals

// Screenshots for X11 sessions, answering the screenshot.* calls
// the Go daemon serves on Wayland. Frames are grabbed with maim; region
// captures crop the frozen frame (what the selection overlay showed) with
// ImageMagick, so the overlay itself never ends up in the picture.
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    property string picturesDir: root.home + "/Pictures"
    readonly property string screenshotsDir: Platform.screenshotsDir

    // output name -> frozen frame path
    property var frozen: ({})
    // Captures still reading a frozen frame; release waits for them.
    property int pendingGrabs: 0
    property bool releaseRequested: false

    function releaseFrozen() {
        const paths = Object.keys(root.frozen).map(k => root.frozen[k]);
        root.frozen = {};
        root.releaseRequested = false;
        if (paths.length > 0)
            root.run(["rm", "-f"].concat(paths), null);
    }

    Process {
        id: picturesProc
        command: ["xdg-user-dir", "PICTURES"]
        running: true
        stdout: StdioCollector {
            id: picturesOut
            onStreamFinished: {
                const dir = picturesOut.text.trim();
                if (dir && dir !== root.home)
                    root.picturesDir = dir;
            }
        }
    }

    Component {
        id: processComponent
        Process {
            id: proc
            property var done: null
            stdout: StdioCollector {
                id: out
            }
            stderr: StdioCollector {
                id: err
            }
            onExited: code => {
                const cb = proc.done;
                const text = out.text;
                const errText = err.text;
                proc.done = null;
                if (cb)
                    cb(code, text, errText);
                proc.destroy();
            }
        }
    }

    function run(argv, done) {
        const proc = processComponent.createObject(root, {command: argv, done: done});
        proc.running = true;
    }

    function screenByName(name) {
        const screens = Quickshell.screens || [];
        for (let i = 0; i < screens.length; i++)
            if (screens[i].name === name)
                return screens[i];
        return null;
    }

    function screenAt(x, y) {
        const screens = Quickshell.screens || [];
        for (let i = 0; i < screens.length; i++) {
            const s = screens[i];
            if (x >= s.x && x < s.x + s.width && y >= s.y && y < s.y + s.height)
                return s;
        }
        return screens.length > 0 ? screens[0] : null;
    }

    function geometry(s) {
        return s.width + "x" + s.height + "+" + s.x + "+" + s.y;
    }

    function timestamp() {
        const d = new Date();
        const p = n => (n < 10 ? "0" : "") + n;
        return d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate()) + "-" + p(d.getHours()) + "-" + p(d.getMinutes()) + "-" + p(d.getSeconds());
    }

    // Writes the rect (global coordinates) to `out`: cropped from the frozen
    // frame of the screen containing it, or grabbed live.
    readonly property string grabScript: `
out="$1"; frozen="$2"; gx="$3"; gy="$4"; w="$5"; h="$6"; ox="$7"; oy="$8"
mkdir -p "$(dirname "$out")"
if [ -n "$frozen" ] && [ -f "$frozen" ]; then
    magick "$frozen" -crop "\${w}x\${h}+$((gx-ox))+$((gy-oy))" +repage "$out" || exit 1
else
    maim -u -g "\${w}x\${h}+\${gx}+\${gy}" "$out" || exit 1
fi
echo "$out"
`

    function grab(out, x, y, w, h, outputName, done) {
        const s = outputName ? root.screenByName(outputName) : root.screenAt(x + w / 2, y + h / 2);
        const frozenPath = s ? (root.frozen[s.name] || "") : "";
        const ox = s ? s.x : 0;
        const oy = s ? s.y : 0;
        root.pendingGrabs++;
        root.run(["sh", "-c", root.grabScript, "sh", out, frozenPath, String(x), String(y), String(w), String(h), String(ox), String(oy)], (code, text, errText) => {
            root.pendingGrabs--;
            if (root.pendingGrabs === 0 && root.releaseRequested)
                root.releaseFrozen();
            done(code === 0 ? text.trim() : "", errText);
        });
    }

    // ---- calls ----

    function call(method, params, reply) {
        switch (method) {
        case "screenshot.dir":
            reply({dir: root.screenshotsDir}, undefined);
            return;
        case "screenshot.frame": {
            const s = root.screenByName(params.output);
            if (!s)
                return reply(null, "output not found: " + params.output);
            const path = root.runtimeDir + "/berserker-freeze-" + s.name + ".png";
            root.run(["maim", "-u", "-g", root.geometry(s), path], (code, text, errText) => {
                if (code !== 0)
                    return reply(null, "maim: " + errText.trim());
                const next = Object.assign({}, root.frozen);
                next[s.name] = path;
                root.frozen = next;
                reply({path: path}, undefined);
            });
            return;
        }
        case "screenshot.release":
            if (root.pendingGrabs > 0)
                root.releaseRequested = true;
            else
                root.releaseFrozen();
            reply({ok: true}, undefined);
            return;
        case "screenshot.capture": {
            let x, y, w, h, output = params.output || "";
            if (params.mode === "region") {
                x = params.x;
                y = params.y;
                w = params.width;
                h = params.height;
                if (w <= 0 || h <= 0)
                    return reply(null, "empty region");
            } else {
                const s = output ? root.screenByName(output) : root.screenAt(0, 0);
                if (!s)
                    return reply(null, "output not found: " + output);
                output = s.name;
                x = s.x;
                y = s.y;
                w = s.width;
                h = s.height;
            }
            const out = params.outPath || (root.screenshotsDir + "/Screenshot_" + root.timestamp() + ".png");
            root.grab(out, x, y, w, h, output, (path, errText) => {
                if (!path)
                    return reply(null, "capture failed: " + errText.trim());
                if (params.clipboard)
                    root.run(["xclip", "-selection", "clipboard", "-t", "image/png", "-i", path], null);
                reply({path: path, width: w, height: h}, undefined);
            });
            return;
        }
        default:
            reply(null, "not available on X11: " + method);
        }
    }
}
