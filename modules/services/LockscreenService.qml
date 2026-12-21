pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick
import qs.config
import qs.modules.globals
import qs.modules.theme

QtObject {
    id: root

    function toggle() {
        GlobalStates.lockscreenVisible = !GlobalStates.lockscreenVisible;
    }

    function lock() {
        GlobalStates.lockscreenVisible = true;
    }

    function unlock() {
        GlobalStates.lockscreenVisible = false;
    }

    // Commands that mean "use Berserker's themed i3lock-color locker".
    // "i3lock --nofork" was the old default, so configs saved with it get
    // the themed locker too.
    function isDefaultX11Command(cmd) {
        const c = (cmd ?? "").trim();
        return c === "" || c === "i3lock --nofork";
    }

    // QML color -> i3lock-color's rrggbbaa
    function hexColor(c, alpha) {
        const a = alpha === undefined ? c.a : alpha;
        const h = v => Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16).padStart(2, "0");
        return h(c.r) + h(c.g) + h(c.b) + h(a);
    }

    // X11 locker command for the x11Locker process in shell.qml. Defaults
    // to i3lock-color laid out like the distro's i3 lock.sh, in the current
    // palette; plain i3lock rejects
    // the extra flags and exits at once, so the script then falls back to
    // a plain solid-color i3lock instead of leaving the session unlocked.
    function x11LockCommand() {
        const custom = Config.lockscreen?.x11Command ?? "";
        if (!root.isDefaultX11Command(custom))
            return ["sh", "-c", custom];
        // XFCE: its own locker (xflock4 -> xfce4-screensaver). xflock4
        // returns once the screen is locked, so wait while it stays locked:
        // the process runs for as long as the session is locked, as i3lock
        // --nofork does.
        if (Platform.isXfce)
            return ["sh", "-c", root.xfceLockScript];

        // Mirrors Berserk Arch's stock i3 lock (berserk-config-i3wm,
        // ~/.config/i3/lock.sh): solid background and no blur, so it's
        // instant under software rendering in VMs. Its Tokyo Night colours
        // map to the live palette roles below.
        const font = Config.theme?.monoFont || "Iosevka";
        const use12h = Config.bar?.use12hFormat ?? false;
        const bg = root.hexColor(Colors.background, 1);        // #1a1b26
        const inside = root.hexColor(Colors.background, 0.9);  // #1a1b26e6
        const fg = root.hexColor(Colors.overBackground, 1);    // #c0caf5
        const dim = root.hexColor(Colors.outline, 1);          // #565f73
        const accent = root.hexColor(Colors.primary, 1);       // blue #7aa2f7
        const busy = root.hexColor(Colors.yellow, 1);          // yellow #e0af68
        const ok = root.hexColor(Colors.green, 1);             // green #9ece6a
        const error = root.hexColor(Colors.error, 1);          // red #f7768e
        const clear = "00000000";

        const args = [
            "--ignore-empty-password",
            "--clock",
            "--force-clock",
            "--indicator",
            "--color=" + bg,
            "--radius=110",
            "--ring-width=7",
            "--inside-color=" + inside,
            "--ring-color=" + accent,
            "--insidever-color=" + inside,
            "--ringver-color=" + busy,
            "--insidewrong-color=" + inside,
            "--ringwrong-color=" + error,
            "--line-color=" + clear,
            "--separator-color=" + clear,
            "--keyhl-color=" + ok,
            "--bshl-color=" + error,
            "--time-str=" + (use12h ? "%I:%M %p" : "%H:%M"),
            "--date-str=%A, %d %B",
            "--time-color=" + fg,
            "--date-color=" + dim,
            "--time-font=" + font,
            "--date-font=" + font,
            "--time-size=34",
            "--date-size=15",
            "--greeter-text=\uf023 berserkarch locked",
            "--greeter-color=" + accent,
            "--greeter-font=" + font,
            "--greeter-size=15",
            "--greeter-pos=w/2:h/2+180",
            "--verif-text=verifying…",
            "--wrong-text=denied",
            "--noinput-text=",
            "--verif-color=" + busy,
            "--wrong-color=" + error,
            "--modif-color=" + error,
            "--layout-color=" + dim,
            "--verif-font=" + font,
            "--wrong-font=" + font
        ];
        const script = 'bg="$1"; shift; i3lock --nofork "$@" || exec i3lock --nofork --color="$bg"';
        return ["sh", "-c", script, "berserker-lock", bg].concat(args);
    }

    readonly property string xfceLockScript: 'xflock4 || exit 1; sleep 1; '
        + 'while xfce4-screensaver-command -q 2>/dev/null | grep -q "is active"; do sleep 1; done'

    property IpcHandler ipc: IpcHandler {
        target: "lockscreen"

        function toggle() {
            root.toggle();
        }

        function lock() {
            root.lock();
        }

        function unlock() {
            root.unlock();
        }
    }
}
