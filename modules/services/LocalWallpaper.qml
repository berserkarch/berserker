pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.modules.globals

// Wallpaper manager for the standalone shell (X11, Hyprland): lists the
// images in the configured folders for the dashboard's Wallpapers tab, and
// sets the chosen one with feh on X11, xfdesktop (through xfconf) on XFCE,
// or awww on Hyprland. Berserker never draws a wallpaper itself. On XFCE
// xfdesktop's desktop window covers the root window, so feh's image would
// never be seen there.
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
    // Monitors with their own wallpaper (screen name -> path); the others
    // show currentWallpaper.
    property var perScreenWallpapers: ({})
    readonly property bool hasPerScreen: Object.keys(root.perScreenWallpapers).length > 0
    // feh sets one file per monitor in every mode but tile; xfdesktop has
    // a setting per monitor in every mode
    readonly property bool perScreenSupported: Platform.isHyprland || Platform.isXfce || root.mode !== "tile"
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
    // awww animates GIFs; feh would only show their first frame, so the scan
    // lists them on Hyprland only.
    readonly property bool showsGifs: Platform.isHyprland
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

    // Still frame of the wallpaper, used by the lock screen, the overview's
    // workspace backgrounds and the players' blurred backdrop. Static images
    // are their own frame; for a GIF (Hyprland only: awww animates it) the
    // cached scan thumbnail stands in.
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

    // With a screen name, sets that monitor's own wallpaper; without one,
    // the wallpaper of every monitor that has none of its own (and the one
    // the colours come from).
    function setWallpaper(path, targetScreen) {
        if (!path)
            return;
        if (targetScreen) {
            const map = Object.assign({}, root.perScreenWallpapers);
            map[targetScreen] = path;
            root.perScreenWallpapers = map;
        } else {
            root.currentWallpaper = path;
            root.runMatugen();
        }
        root.initialLoadCompleted = true;
        root.apply();
        root.saveState();
    }

    // That monitor goes back to the shared wallpaper.
    function clearPerScreenWallpaper(screenName) {
        if (root.perScreenWallpapers[screenName] === undefined)
            return;
        const map = Object.assign({}, root.perScreenWallpapers);
        delete map[screenName];
        root.perScreenWallpapers = map;
        root.apply();
        root.saveState();
    }

    function wallpaperFor(screenName) {
        return (screenName && root.perScreenWallpapers[screenName]) || root.currentWallpaper;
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

    // awww needs its daemon; start it if the session didn't. Arguments:
    // <resize> <file> for every output, or <resize> then <output> <file>
    // pairs.
    readonly property string awwwScript: `
resize="$1"; shift
awww query >/dev/null 2>&1 || {
    setsid -f awww-daemon >/dev/null 2>&1
    for i in $(seq 50); do sleep 0.1; awww query >/dev/null 2>&1 && break; done
}
[ $# -eq 1 ] && exec awww img --resize "$resize" "$1"
while [ $# -ge 2 ]; do
    awww img --resize "$resize" -o "$1" "$2"
    shift 2
done
`

    // feh gives the first file to Xinerama monitor 0, the second to 1, ...
    // (the order of xrandr --listmonitors). Arguments: <mode> <default
    // file> then <monitor>=<file> for the monitors with their own.
    readonly property string fehScript: `
mode="$1"; def="$2"; shift 2
files=()
while read -r name; do
    f="$def"
    for pair in "$@"; do
        [ "\${pair%%=*}" = "$name" ] && f="\${pair#*=}"
    done
    files+=("$f")
done < <(xrandr --listactivemonitors 2>/dev/null | awk 'NR > 1 {print $NF}')
[ \${#files[@]} -gt 0 ] || files=("$def")
exec feh --no-fehbg --bg-"$mode" "\${files[@]}"
`

    // xfdesktop's image-style for each mode: zoomed (fill and crop),
    // centered, scaled, tiled.
    readonly property var xfdesktopStyles: ({fill: 5, center: 1, scale: 4, tile: 2})

    // xfdesktop keeps a wallpaper per monitor (named as xrandr names it)
    // and per workspace, so set it on every workspace of every active
    // monitor; xfdesktop shows the change right away. Arguments:
    // <image-style> <default file> then <monitor>=<file> for the monitors
    // with their own.
    readonly property string xfdesktopScript: `
style="$1"; def="$2"; shift 2
n=$(xprop -root -notype _NET_NUMBER_OF_DESKTOPS 2>/dev/null | awk '{print $NF}')
case "$n" in ''|*[!0-9]*) n=1;; esac
monitors=$(xrandr --listactivemonitors 2>/dev/null | awk 'NR > 1 {print $NF}')
for name in $monitors; do
    f="$def"
    for pair in "$@"; do
        [ "\${pair%%=*}" = "$name" ] && f="\${pair#*=}"
    done
    i=0
    while [ "$i" -lt "$n" ]; do
        base="/backdrop/screen0/monitor$name/workspace$i"
        xfconf-query -c xfce4-desktop -p "$base/image-style" -n -t int -s "$style"
        xfconf-query -c xfce4-desktop -p "$base/last-image" -n -t string -s "$f"
        i=$((i + 1))
    done
done
`

    function apply() {
        if (!Platform.standalone || !root.currentWallpaper)
            return;
        const own = Object.keys(root.perScreenWallpapers);
        if (Platform.isHyprland) {
            const resize = ({fill: "crop", scale: "fit", center: "no"})[root.mode] || "crop";
            let args = [root.currentWallpaper];
            if (own.length > 0) {
                args = [];
                for (const screen of Quickshell.screens)
                    args.push(screen.name, root.wallpaperFor(screen.name));
            }
            Quickshell.execDetached(["sh", "-c", root.awwwScript, "sh", resize].concat(args));
            return;
        }
        if (Platform.isXfce) {
            const pairs = own.map(name => name + "=" + root.perScreenWallpapers[name]);
            Quickshell.execDetached(["sh", "-c", root.xfdesktopScript, "sh", String(root.xfdesktopStyles[root.mode] ?? 5), root.currentWallpaper].concat(pairs));
            return;
        }
        if (own.length === 0 || !root.perScreenSupported) {
            Quickshell.execDetached(["feh", "--no-fehbg", "--bg-" + root.mode, root.currentWallpaper]);
            return;
        }
        const pairs = own.map(name => name + "=" + root.perScreenWallpapers[name]);
        Quickshell.execDetached(["bash", "-c", root.fehScript, "bash", root.mode, root.currentWallpaper].concat(pairs));
    }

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
        // The user's own matugen templates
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
thumbs="$1"; gifs="$2"; shift 2
mkdir -p "$thumbs"
names=(-iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.bmp' -o -iname '*.tif' -o -iname '*.tiff')
[ "$gifs" = 1 ] && names+=(-o -iname '*.gif')
list=$(for d in "$@"; do
    [ -d "$d" ] && find -L "$d" -name '.*' -prune -o -type f \\( "\${names[@]}" \\) -print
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
        command: ["bash", "-c", root.scanScript, "_", root.thumbDir, root.showsGifs ? "1" : "0"].concat(root.wallpaperDirs)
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
        stateView.setText(JSON.stringify({wallpaper: root.currentWallpaper, perScreen: root.perScreenWallpapers, matugenScheme: root.currentMatugenScheme}));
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
                if (data.perScreen && typeof data.perScreen === "object")
                    root.perScreenWallpapers = data.perScreen;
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
