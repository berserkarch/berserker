import QtQuick
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.modules.globals

QtObject {
    id: root

    property var windowData: null

    // Wayland toplevel handle for ScreencopyView. X11 has none, and
    // touching the Hyprland/ToplevelManager singletons there only spawns
    // failing protocol and socket connections.
    readonly property var toplevel: {
        if (!Platform.isWayland)
            return null;
        const bare = value => String(value ?? "").toLowerCase().replace(/^0x/, "");
        const address = bare(windowData?.address);
        if (address.length > 0) {
            const hyprlandWindow = Hyprland.toplevels.values.find(window =>
                bare(window.address) === address
            );
            if (hyprlandWindow?.wayland)
                return hyprlandWindow.wayland;
        }

        const toplevels = ToplevelManager.toplevels.values;
        const appId = String(windowData?.class ?? "").toLowerCase();
        const title = String(windowData?.title ?? "");
        const appMatches = appId.length > 0
            ? toplevels.filter(window => String(window.appId ?? "").toLowerCase() === appId)
            : [];
        const appTitleMatch = title.length > 0
            ? appMatches.find(window => window.title === title)
            : null;
        if (appTitleMatch)
            return appTitleMatch;
        if (appMatches.length === 1)
            return appMatches[0];

        const titleMatches = title.length > 0
            ? toplevels.filter(window => window.title === title)
            : [];
        return titleMatches.length === 1 ? titleMatches[0] : null;
    }
}
