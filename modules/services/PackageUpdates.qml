pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Pending Arch package updates: official repositories via `checkupdates`
// (pacman-contrib, uses a temporary database so it never touches the real
// one) and the AUR via `yay -Qua` (or `paru -Qua`). Checked hourly, on demand
// and when the popup opens after the last check went stale.
Singleton {
    id: root

    // [{name, from, to}]
    property var repoUpdates: []
    property var aurUpdates: []
    // Installed AUR (foreign) packages: [{name, version}]
    property var aurInstalled: []
    readonly property int repoCount: repoUpdates.length
    readonly property int aurCount: aurUpdates.length
    readonly property int count: repoCount + aurCount

    property bool checking: false
    property bool checked: false
    property bool aurHelperFound: true
    property string aurHelper: ""
    property date lastChecked: new Date(0)
    property string error: ""

    // Prints "#REPO" / "#AUR <helper>" section markers followed by
    // "name old -> new" lines. checkupdates exits 2 when nothing is pending.
    readonly property string checkScript: `
echo "#REPO"
timeout 90 checkupdates 2>/dev/null; rc=$?
[ "$rc" -ne 0 ] && [ "$rc" -ne 2 ] && echo "#REPO_ERROR $rc"
if command -v yay >/dev/null 2>&1; then
    echo "#AUR yay"; timeout 90 yay -Qua 2>/dev/null
elif command -v paru >/dev/null 2>&1; then
    echo "#AUR paru"; timeout 90 paru -Qua 2>/dev/null
else
    echo "#AUR"
fi
echo "#AURPKGS"
pacman -Qm 2>/dev/null
true`

    function check() {
        if (checkProc.running)
            return;
        root.checking = true;
        checkProc.running = true;
    }

    // Re-check if the last result is older than five minutes.
    function checkIfStale() {
        if (Date.now() - root.lastChecked.getTime() > 5 * 60 * 1000)
            root.check();
    }

    function parseLine(line) {
        // "name old -> new" (yay may append "[ignored]")
        const m = line.trim().match(/^(\S+)\s+(\S+)\s+->\s+(\S+)/);
        return m ? {name: m[1], from: m[2], to: m[3]} : null;
    }

    function apply(text) {
        const repo = [], aur = [], installed = [];
        let section = "", repoError = "";
        for (const raw of text.split("\n")) {
            const line = raw.trim();
            if (line === "")
                continue;
            if (line === "#REPO") {
                section = "repo";
                continue;
            }
            if (line.startsWith("#REPO_ERROR")) {
                repoError = "checkupdates failed (exit " + line.split(" ")[1] + ")";
                continue;
            }
            if (line === "#AURPKGS") {
                section = "aurpkgs";
                continue;
            }
            if (section === "aurpkgs") {
                const parts = line.split(/\s+/);
                // Debug symbol packages are build by-products, not packages anyone picked.
                if (parts.length >= 2 && !parts[0].endsWith("-debug"))
                    installed.push({name: parts[0], version: parts[1]});
                continue;
            }
            if (line.startsWith("#AUR")) {
                section = "aur";
                root.aurHelper = line.substring(4).trim();
                root.aurHelperFound = root.aurHelper !== "";
                continue;
            }
            const entry = root.parseLine(line);
            if (!entry)
                continue;
            (section === "aur" ? aur : repo).push(entry);
        }
        const byName = (a, b) => a.name.localeCompare(b.name);
        root.repoUpdates = repo.sort(byName);
        root.aurUpdates = aur.sort(byName);
        root.aurInstalled = installed.sort(byName);
        root.error = repoError;
        root.lastChecked = new Date();
        root.checked = true;
        root.checking = false;
    }

    // Opens the configured terminal running a full system upgrade.
    function upgradeInTerminal() {
        const helper = root.aurHelper !== "" ? root.aurHelper : "sudo pacman";
        TerminalService.execDetached(helper + " -Syu; echo; read -n 1 -s -r -p 'Done. Press any key to close.'");
    }

    Process {
        id: checkProc
        command: ["bash", "-c", root.checkScript]
        stdout: StdioCollector {
            onStreamFinished: root.apply(this.text)
        }
        onExited: code => {
            if (root.checking && code !== 0) {
                root.checking = false;
                root.error = "update check failed";
            }
        }
    }

    Timer {
        interval: 60 * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.check()
    }
}
