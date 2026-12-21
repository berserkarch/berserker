import QtQuick
import qs.modules.components
import qs.modules.globals
import qs.modules.services
import qs.modules.theme
import Quickshell.Io

ActionGrid {
    id: root

    signal itemSelected

    layout: "row"
    buttonSize: 48
    iconSize: 20
    spacing: 8

    Process {
        id: actionProcess
        running: false
    }

    Component.onCompleted: {
        root.forceActiveFocus();
    }

    actions: [
        {
            icon: Icons.lock,
            tooltip: I18n.t("powermenu.lock_session"),
            command: "loginctl lock-session"
        },
        {
            icon: Icons.suspend,
            tooltip: I18n.t("powermenu.suspend"),
            command: "systemctl suspend"
        },
        {
            icon: "",
            iconUrl: Qt.resolvedUrl("../../../assets/icons/snowflake-bold.svg"),
            tooltip: I18n.t("powermenu.hibernate"),
            command: "systemctl hibernate"
        },
        {
            icon: Icons.logout,
            tooltip: I18n.t("powermenu.exit_berserker"),
            command: "berserker:logout"
        },
        {
            icon: Icons.reboot,
            tooltip: I18n.t("powermenu.reboot"),
            command: "systemctl reboot"
        },
        {
            icon: Icons.shutdown,
            tooltip: I18n.t("powermenu.power_off"),
            command: "systemctl poweroff"
        }
    ]

    onActionTriggered: action => {
        console.log("Action triggered:", action.command);
        if (Platform.standalone && action.command === "loginctl lock-session") {
            // Lock directly rather than through logind's Lock signal
            LockscreenService.lock();
            root.itemSelected();
            return;
        }
        // Log out of the window manager
        if (action.command === "berserker:logout") {
            if (Platform.isHyprland) {
                HyprlandWm.dispatch("exit");
                root.itemSelected();
                return;
            }
            // XFCE: through xfce4-session (no dialog), which saves the session
            // as the user set it and stops its clients cleanly
            actionProcess.command = Platform.isXfce ? ["xfce4-session-logout", "--logout"]
                : ["sh", "-c", X11Wm.isI3 ? "i3-msg exit" : 'loginctl terminate-session "$XDG_SESSION_ID"'];
            actionProcess.running = true;
            root.itemSelected();
            return;
        }
        if (action.command) {
            actionProcess.command = ["/bin/bash", "-c", action.command];
            console.log("Starting process with command:", actionProcess.command);
            actionProcess.running = true;
        }
        root.itemSelected();
    }
}
