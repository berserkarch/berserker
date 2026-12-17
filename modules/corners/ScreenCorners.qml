import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.modules.services
import qs.config
import qs.modules.bar.workspaces // For CompositorData
import qs.modules.globals
import qs.modules.components

PanelWindow {
    id: screenCorners

    property var monitor: null
    property bool activeWindowFullscreen: false

    function updateFullscreen() {
        const mon = BerserkerctlService.monitorFor(screen);
        if (mon) {
            monitor = mon;
        }

        activeWindowFullscreen = CompositorData.monitorHasFullscreen(monitor);
    }

    Connections {
        target: CompositorData
        function onWindowListChanged() { screenCorners.updateFullscreen(); }
    }

    Connections {
        target: BerserkerctlService.monitors
        function onValuesChanged() { screenCorners.updateFullscreen(); }
    }

    Component.onCompleted: {
        applyLayerShell();
        updateFullscreen();
    }

    visible: Config.theme.enableCorners && Config.roundness > 0 && !activeWindowFullscreen

    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    // Layer-shell settings only exist on Wayland: declaring them on X11
    // aborts the window's setup (see Platform.qml).
    function applyLayerShell() {
        if (!Platform.isWayland)
            return;
        WlrLayershell.layer = WlrLayer.Overlay;
        WlrLayershell.namespace = "berserker:screenCorners";
    }

    X11WindowHelper {}
    mask: Region {
        item: null
    }

    anchors {
        top: true
        left: true
        right: true
        bottom: true
    }

    ScreenCornersContent {
        id: cornersContent
        anchors.fill: parent
        hasFullscreenWindow: screenCorners.activeWindowFullscreen
    }
}
