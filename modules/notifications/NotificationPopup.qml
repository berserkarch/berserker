import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.modules.services
import qs.modules.globals
import qs.modules.components

Scope {
    id: notificationPopup

    PanelWindow {
        id: root
        visible: (Notifications.popupList.length > 0)
        screen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null

        // Layer-shell settings only exist on Wayland: declaring them on X11
        // aborts the window's setup (see Platform.qml).
        function applyLayerShell() {
            if (!Platform.isWayland)
                return;
            WlrLayershell.layer = WlrLayer.Overlay;
        }
        Component.onCompleted: applyLayerShell()

        X11WindowHelper {}
        exclusiveZone: 0

        anchors {
            top: true
            right: true
            bottom: true
        }

        mask: Region {
            item: listview.contentItem
        }

        color: "transparent"
        implicitWidth: 350

        NotificationListView {
            id: listview
            anchors {
                top: parent.top
                bottom: parent.bottom
                right: parent.right
                rightMargin: 8
                topMargin: 8
            }
            width: parent.width - 8
            popup: true
        }
    }
}
