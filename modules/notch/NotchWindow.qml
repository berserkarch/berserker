import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.modules.services
import qs.modules.globals
import qs.config
import qs.modules.components

/*
PanelWindow {
    id: notchPanel

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"

    readonly property alias screenVisibilities: notchContent.screenVisibilities
    readonly property alias notchPosition: notchContent.notchPosition
    readonly property alias hoverActive: notchContent.hoverActive
    readonly property alias screenNotchOpen: notchContent.screenNotchOpen
    readonly property alias reveal: notchContent.reveal

    FocusGrab {
        id: focusGrab
        windows: {
            let windowList = [notchPanel];
            // Agregar la barra de esta pantalla al focus grab cuando el notch este abierto
            if (notchContent.barPanelRef && (screenVisibilities.launcher || screenVisibilities.dashboard || screenVisibilities.powermenu || screenVisibilities.tools)) {
                windowList.push(notchContent.barPanelRef);
            }
            return windowList;
        }
        active: notchPanel.screenNotchOpen

        onCleared: {
            Visibilities.setActiveModule("");
        }
    }

    exclusionMode: ExclusionMode.Ignore
    // Layer-shell settings only exist on Wayland: declaring them on X11
    // aborts the window's setup (see Platform.qml).
    function applyLayerShell() {
        if (!Platform.isWayland)
            return;
        WlrLayershell.layer = WlrLayer.Overlay;
        WlrLayershell.keyboardFocus = WlrKeyboardFocus.None;
    }

    X11WindowHelper {}

    mask: Region {
        item: notchContent.notchHitbox
    }

    Component.onCompleted: {
        applyLayerShell();
        Visibilities.registerNotchPanel(screen.name, notchPanel);
        Visibilities.registerNotch(screen.name, notchContent.notchContainerRef);
    }

    Component.onDestruction: {
        Visibilities.unregisterNotchPanel(screen.name);
        Visibilities.unregisterNotch(screen.name);
    }

    NotchContent {
        id: notchContent
        anchors.fill: parent
        screen: notchPanel.screen
    }
}
*/
Item {
    id: notchPanel
    visible: false
}
