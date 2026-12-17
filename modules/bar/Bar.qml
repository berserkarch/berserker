import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.modules.globals
import qs.config
import qs.modules.components

PanelWindow {
    id: panel

    property alias barPosition: barContent.barPosition
    property alias orientation: barContent.orientation
    property alias pinned: barContent.pinned
    property alias hoverActive: barContent.hoverActive
    readonly property alias isMouseOverBar: barContent.isMouseOverBar
    readonly property alias reveal: barContent.reveal

    anchors {
        top: barPosition !== "bottom"
        bottom: barPosition !== "top"
        left: barPosition !== "right"
        right: barPosition !== "left"
    }

    color: "transparent"

    // Layer-shell settings only exist on Wayland: declaring them on X11
    // aborts the window's setup (see Platform.qml).
    function applyLayerShell() {
        if (!Platform.isWayland)
            return;
        WlrLayershell.layer = WlrLayer.Overlay;
        WlrLayershell.keyboardFocus = WlrKeyboardFocus.None;
    }

    X11WindowHelper {}

    // Space reservation is handled by ReservationWindows.qml to avoid initialization races
    // and provide unified control over exclusive zones.
    exclusiveZone: 0
    exclusionMode: ExclusionMode.Ignore

    // Altura implicita incluye espacio extra para animaciones / futuros elementos.

    implicitHeight: orientation === "horizontal" ? 200 : Screen.height

    mask: Region {
        item: barContent.barHitbox
    }

    Component.onCompleted: {
        applyLayerShell();
        Visibilities.registerBar(screen.name, barContent);
        Visibilities.registerBarPanel(screen.name, panel);
    }

    Component.onDestruction: {
        Visibilities.unregisterBar(screen.name);
        Visibilities.unregisterBarPanel(screen.name);
    }

    BarContent {
        id: barContent
        anchors.fill: parent
        screen: panel.screen
    }
}
