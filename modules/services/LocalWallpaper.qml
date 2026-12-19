pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.modules.globals

// Wallpaper manager for the standalone shell (X11, Hyprland): lists the
// images in the configured folders for the dashboard's Wallpapers tab, and
// sets the chosen one with feh on X11 or awww on Hyprland. Berserker never
// draws a wallpaper itself.
//
// The choice is saved in Berserker's state and re-applied on startup, so it
// survives a restart or login (Berserker starts after the window manager's
// own wallpaper command). `--no-fehbg` leaves ~/.fehbg alone.
//
// Provides the same API as the Wayland Wallpaper.qml manager that the tab
// uses. Colours come from a bundled preset (theme.x11ColorPreset), or, with
// no preset, from the wallpaper through matugen, which writes
// ~/.cache/berserker/colors.json with assets/matugen/config.toml (and the
// user's own matugen templates in a second run).
Singleton {
    id: root

    // ---- API used by WallpapersTab / FilterBar ----
    property list<string> wallpaperPaths: []
    property string currentWallpaper: ""
    property int currentIndex: wallpaperPaths.indexOf(currentWallpaper)
    property list<string> subfolderFilters: []
    property int thumbnailsVersion: 0
    property bool initialLoadCompleted: false
    property var perScreenWallpapers: ({})
    property bool tintEnabled: false
    property list<string> colorPresets: []
    readonly property string activeColorPreset: Config.theme.x11ColorPreset || ""
    property string currentMatugenScheme: "scheme-tonal-spot"
    property var screen: null
    // FilterBar listens for this to rebuild its folder filters.
    readonly property string wallpaperDir: root.wallpaperDirs.join(":")

    // ---- settings ----
    readonly property var wallpaperDirs: Array.from(Config.theme.x11WallpaperDirs || []).map(d => root.expandTilde(String(d)))
    // awww can't tile: on Hyprland the tab offers the other three.
    readonly property var modes: Platform.isHyprland ? ["fill", "center", "scale"] : ["fill", "center", "scale", "tile"]
    readonly property string mode: root.modes.indexOf(Config.theme.x11WallpaperMode) !== -1 ? Config.theme.x11WallpaperMode : "fill"
    readonly property string thumbDir: Platform.cacheHome + "/berserker/wallpaper-thumbnails"
    readonly property string stateFile: Platform.stateHome + "/berserker/wallpaper.json"

    property bool scanning: false

    function expandTilde(path) {
        if (!path || !path.startsWith("~"))
            return path;
        const home = Quickshell.env("HOME");
        return path === "~" ? home : home + path.substring(1);
    }

    function getFileType(path) {
        const ext = String(path).toLowerCase().split(".").pop();
        if (["jpg", "jpeg", "png", "webp", "tif", "tiff", "bmp"].indexOf(ext) !== -1)
            return "image";
        if (ext === "gif")
            return "gif";
        if (["mp4", "webm", "mov", "avi", "mkv"].indexOf(ext) !== -1)
            return "video";
        return "unknown";
    }

    // Folder filter: the name of the folder the image sits in.
    function getSubfolderFromPath(path) {
        const parts = String(path).split("/");
        return parts.length > 1 ? parts[parts.length - 2] : "";
    }

    function getThumbnailPath(path) {
        return root.thumbDir + "/" + Qt.md5(path) + ".jpg";
    }

    // Still frame of the wallpaper, used by the overview's workspace
    // backgrounds and the players' blurred backdrop. Static images are
    // their own frame; for GIFs (feh shows their first frame) the cached
    // scan thumbnail stands in, since nothing extracts frames here.
    function getLockscreenFramePath(path) {
        if (!path)
            return "";
        const type = root.getFileType(path);
        if (type === "image")
            return path;
        if (type === "gif")
            return root.getThumbnailPath(path);
        return "";
    }

    // ---- setting the wallpaper ----

    function setWallpaper(path, targetScreen) {
        if (!path)
            return;
        root.currentWallpaper = path;
        root.initialLoadCompleted = true;
        root.apply();
        root.runMatugen();
        root.saveState();
    }

    function setWallpaperByIndex(index) {
        if (index >= 0 && index < root.wallpaperPaths.length)
            root.setWallpaper(root.wallpaperPaths[index]);
    }

    function nextWallpaper() {
        if (root.wallpaperPaths.length === 0)
            return;
        const i = root.wallpaperPaths.indexOf(root.currentWallpaper);
        root.setWallpaperByIndex((i + 1) % root.wallpaperPaths.length);
    }

    function previousWallpaper() {
        if (root.wallpaperPaths.length === 0)
            return;
        const i = root.wallpaperPaths.indexOf(root.currentWallpaper);
        root.setWallpaperByIndex(i <= 0 ? root.wallpaperPaths.length - 1 : i - 1);
    }

    function setMode(newMode) {
        if (root.modes.indexOf(newMode) === -1)
            return;
        Config.theme.x11WallpaperMode = newMode;
    }

    onModeChanged: {
        if (root.stateLoaded && root.currentWallpaper)
            root.apply();
    }

    // awww needs its daemon; start it if the session didn't.
    readonly property string awwwScript: `
awww query >/dev/null 2>&1 || {
    setsid -f awww-daemon >/dev/null 2>&1
    for i in $(seq 50); do sleep 0.1; awww query >/dev/null 2>&1 && break; done
}
exec awww img --resize "$1" "$2"
`

    function apply() {
        if (!Platform.standalone || !root.currentWallpaper)
            return;
        if (Platform.isHyprland) {
            const resize = ({fill: "crop", scale: "fit", center: "no"})[root.mode] || "crop";
            Quickshell.execDetached(["sh", "-c", root.awwwScript, "sh", resize, root.currentWallpaper]);
            return;
        }
        Quickshell.execDetached(["feh", "--no-fehbg", "--bg-" + root.mode, root.currentWallpaper]);
    }

    // Per-screen and video wallpapers need the shell to draw the wallpaper.
    function clearPerScreenWallpaper(screenName) {}
    function requestVideoSync() {}

    // ---- colours ----

    readonly property string presetsDir: Quickshell.shellDir + "/assets/colors"
    readonly property string matugenConfig: Quickshell.shellDir + "/assets/matugen/config.toml"

    function setColorPreset(name) {
        if (root.colorPresets.indexOf(name) !== -1)
            Config.theme.x11ColorPreset = name;
    }

    // Colours from the wallpaper. The preset is dropped once matugen has
    // written colors.json: Colors.qml switches to that file then, and a
    // file that doesn't exist yet can't be watched.
    property bool dropPresetAfterMatugen: false

    function setMatugenScheme(name) {
        root.currentMatugenScheme = name;
        root.saveState();
        root.dropPresetAfterMatugen = root.activeColorPreset !== "";
        root.startMatugen();
    }

    // Wallpaper colours, unless a preset is in use.
    function runMatugen() {
        if (root.activeColorPreset === "")
            root.startMatugen();
    }

    function startMatugen() {
        if (!root.currentWallpaper || root.getFileType(root.currentWallpaper) !== "image") {
            root.dropPresetAfterMatugen = false;
            return;
        }
        const args = ["image", root.currentWallpaper, "--source-color-index", "0", "-t", root.currentMatugenScheme];
        if (Config.theme.lightMode)
            args.push("-m", "light");
        matugenProc.running = false;
        matugenProc.command = ["matugen"].concat(args, ["-c", root.matugenConfig]);
        matugenProc.running = true;
        // The user's own matugen templates, as on the daemon
        Quickshell.execDetached(["sh", "-c", "[ -f \"$HOME/.config/matugen/config.toml\" ] && exec matugen \"$@\"", "sh"].concat(args));
    }

    Process {
        id: matugenProc
        stderr: StdioCollector {
            id: matugenErr
        }
        onExited: code => {
            if (code !== 0) {
                console.warn("LocalWallpaper: matugen failed:", matugenErr.text.trim());
                root.dropPresetAfterMatugen = false;
                return;
            }
            if (root.dropPresetAfterMatugen) {
                root.dropPresetAfterMatugen = false;
                Config.theme.x11ColorPreset = "";
            }
        }
    }

    onActiveColorPresetChanged: if (root.stateLoaded) root.runMatugen()

    property Connections lightModeWatcher: Connections {
        target: Config.theme
        function onLightModeChanged() {
            root.runMatugen();
        }
    }

    Process {
        id: presetLister
        command: ["find", root.presetsDir, "-mindepth", "1", "-maxdepth", "1", "-type", "d", "-printf", "%f\\n"]
        running: Platform.standalone
        stdout: StdioCollector {
            onStreamFinished: root.colorPresets = this.text.split("\n").filter(n => n !== "").sort()
        }
    }

    // ---- scanning ----

    function refresh() {
        if (!Platform.standalone || scanProcess.running)
            return;
        root.scanning = true;
        scanProcess.running = true;
    }

    // Folder filters are worked out from the scan itself.
    function scanSubfolders() {}

    // Prints every image path, then makes any missing thumbnails and prints
    // "#THUMBS" when done.
    readonly property string scanScript: `
thumbs="$1"; shift
mkdir -p "$thumbs"
list=$(for d in "$@"; do
    [ -d "$d" ] && find -L "$d" -name '.*' -prune -o -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.bmp' -o -iname '*.tif' -o -iname '*.tiff' \\) -print
done | sort -u)
printf '%s\\n' "$list"
echo "#LIST_DONE"
printf '%s\\n' "$list" | while IFS= read -r f; do
    [ -n "$f" ] || continue
    t="$thumbs/$(printf '%s' "$f" | md5sum | cut -d' ' -f1).jpg"
    [ -s "$t" ] || magick "$f[0]" -auto-orient -thumbnail '512x512^' -gravity center -extent 512x512 -quality 85 "$t" 2>/dev/null
done
echo "#THUMBS"`

    Process {
        id: scanProcess
        command: ["bash", "-c", root.scanScript, "_", root.thumbDir].concat(root.wallpaperDirs)
        property var found: []
        stdout: SplitParser {
            onRead: line => {
                if (line === "#LIST_DONE") {
                    const paths = scanProcess.found.filter(p => p !== "");
                    scanProcess.found = [];
                    root.wallpaperPaths = paths;
                    const folders = [];
                    for (const p of paths) {
                        const f = root.getSubfolderFromPath(p);
                        if (f && folders.indexOf(f) === -1)
                            folders.push(f);
                    }
                    root.subfolderFilters = folders.sort();
                    root.initialLoadCompleted = true;
                } else if (line === "#THUMBS") {
                    root.thumbnailsVersion++;
                } else {
                    scanProcess.found.push(line);
                }
            }
        }
        onExited: {
            root.scanning = false;
            root.thumbnailsVersion++;
        }
    }

    // ---- persistence ----

    property bool stateLoaded: false

    function saveState() {
        stateView.setText(JSON.stringify({wallpaper: root.currentWallpaper, matugenScheme: root.currentMatugenScheme}));
    }

    // Without a saved choice, show the wallpaper the session set at login
    // as current: from ~/.fehbg on X11, from awww on Hyprland.
    function readFehbg() {
        if (Platform.isHyprland)
            awwwReader.running = true;
        else
            fehbgReader.running = true;
    }

    Process {
        id: awwwReader
        command: ["awww", "query", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let p = "";
                try {
                    const data = JSON.parse(this.text);
                    for (const ns of Object.keys(data)) {
                        const out = (data[ns] || []).find(o => o.displaying && o.displaying.image);
                        if (out) {
                            p = out.displaying.image;
                            break;
                        }
                    }
                } catch (e) {}
                if (p && !root.currentWallpaper)
                    root.currentWallpaper = p;
            }
        }
    }

    Process {
        id: fehbgReader
        command: ["bash", "-c", "grep -o \"'[^']*'\" \"$HOME/.fehbg\" 2>/dev/null | tail -1 | tr -d \"'\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = this.text.trim();
                if (p && !root.currentWallpaper)
                    root.currentWallpaper = p;
            }
        }
    }

    FileView {
        id: stateView
        path: Platform.standalone ? root.stateFile : ""
        blockLoading: false
        atomicWrites: true
        onLoaded: {
            let saved = "";
            try {
                const data = JSON.parse(stateView.text());
                saved = data.wallpaper || "";
                if (data.matugenScheme)
                    root.currentMatugenScheme = data.matugenScheme;
            } catch (e) {}
            root.stateLoaded = true;
            if (saved) {
                root.currentWallpaper = saved;
                root.apply();
            } else {
                root.readFehbg();
            }
        }
        onLoadFailed: {
            root.stateLoaded = true;
            root.readFehbg();
        }
    }

    onWallpaperDirsChanged: root.refresh()

    Component.onCompleted: {
        if (!Platform.standalone)
            return;
        GlobalStates.wallpaperManager = root;
        root.refresh();
    }
}
