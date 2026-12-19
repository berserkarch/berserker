pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.globals

// Screen recording for the standalone shell (X11, Hyprland), answering the
// recorder.* calls, with gpu-screen-recorder. A stop
// sends SIGINT, which makes gpu-screen-recorder finish the file. Videos go
// to <XDG videos folder>/Recordings.
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME") || ""
    property string videosDir: root.home + "/Videos"
    readonly property string dir: root.videosDir + "/Recordings"

    // Set by LocalBackend: delivers "recorder.state" to subscribers.
    property var notify: null

    property string mode: ""
    property string outPath: ""
    property string lastPath: ""
    property double startedAt: 0
    property bool stopping: false
    property string error: ""

    Process {
        command: ["xdg-user-dir", "VIDEOS"]
        running: Platform.standalone
        stdout: StdioCollector {
            onStreamFinished: {
                const d = this.text.trim();
                if (d && d !== root.home)
                    root.videosDir = d;
            }
        }
    }

    Process {
        id: recorder
        stderr: StdioCollector {
            id: recorderErr
        }
        onExited: (code, status) => {
            // Exit codes 130 and 2 are gpu-screen-recorder's SIGINT stops
            const failed = !root.stopping && code !== 0;
            root.error = failed ? "gpu-screen-recorder exited with " + code + ": " + recorderErr.text.trim().split("\n").pop() : "";
            if (failed)
                console.warn("LocalRecorder:", root.error);
            root.lastPath = root.outPath;
            root.outPath = "";
            root.stopping = false;
            root.publish();
        }
    }

    function state() {
        const s = {recording: recorder.running, mode: root.mode};
        if (recorder.running) {
            s.elapsedMs = Date.now() - root.startedAt;
            s.path = root.outPath;
        }
        if (root.lastPath !== "")
            s.lastPath = root.lastPath;
        if (root.error !== "")
            s.error = root.error;
        return s;
    }

    function publish() {
        if (root.notify)
            root.notify("recorder.state", root.state());
    }

    function fileName() {
        // Local time, like screenshots (toISOString would give UTC)
        return Qt.formatDateTime(new Date(), "yyyy-MM-ddTHH-mm-ss") + ".mp4";
    }

    // gpu-screen-recorder's -w target. Wayland records a window through the
    // desktop portal; X11 has no portal there and records the focused window.
    function target(params) {
        switch (params.mode || "screen") {
        case "region":
            return params.region ? ["-w", "region", "-region", params.region] : null;
        case "screen":
            return ["-w", params.output || "screen"];
        case "portal":
        case "window":
            return ["-w", Platform.isX11 ? "focused" : "portal"];
        }
        return null;
    }

    function start(params, reply) {
        if (recorder.running)
            return reply(null, "recording already in progress");
        const w = root.target(params);
        if (!w)
            return reply(null, params.mode === "region" ? "region is required for region mode" : "unknown mode " + params.mode);
        const out = root.dir + "/" + root.fileName();
        // CPU encoding only when the GPU can't encode (no VA-API driver)
        const argv = ["gpu-screen-recorder", "-f", String(params.framerate > 0 ? params.framerate : 60), "-fallback-cpu-encoding", "yes"].concat(w);
        if (params.audioOut && params.audioIn)
            argv.push("-a", "default_output|default_input");
        else if (params.audioOut)
            argv.push("-a", "default_output");
        else if (params.audioIn)
            argv.push("-a", "default_input");
        argv.push("-o", out);
        LocalBackend.run(["mkdir", "-p", root.dir], () => {
            root.mode = params.mode || "screen";
            root.outPath = out;
            root.lastPath = "";
            root.error = "";
            root.stopping = false;
            root.startedAt = Date.now();
            recorder.command = argv;
            recorder.running = true;
            root.publish();
            reply({path: out}, undefined);
        });
    }

    function call(method, params, reply) {
        switch (method) {
        case "recorder.start":
            root.start(params, reply);
            return;
        case "recorder.stop":
            if (!recorder.running)
                return reply({stopped: false}, undefined);
            root.stopping = true;
            recorder.signal(2); // SIGINT
            reply({stopped: true}, undefined);
            return;
        case "recorder.status":
            reply(root.state(), undefined);
            return;
        case "recorder.dir":
            reply({dir: root.dir}, undefined);
            return;
        default:
            reply(null, "not available in the standalone shell: " + method);
        }
    }
}
