pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.modules.services
import qs.modules.components
import qs.modules.theme
import qs.modules.globals
import qs.config

// Ring gauge for one system resource (CPU, RAM or storage), styled like the
// battery indicator. Clicking it opens the dashboard's Metrics tab.
Item {
    id: root

    required property var bar
    // 0-100
    property real value: 0
    property string icon: ""
    property string tooltipText: ""

    property bool vertical: bar.orientation === "vertical"
    property bool isHovered: false
    property bool layerEnabled: true

    property real radius: 0
    property real startRadius: radius
    property real endRadius: radius

    // Green when low, red when high.
    function usageColor() {
        const pct = Math.max(0, Math.min(100, root.value));
        if (pct <= 15)
            return Colors.green;
        if (pct >= 85)
            return Colors.red;
        const ratio = (pct - 15) / (85 - 15);
        return Qt.rgba(Colors.green.r + (Colors.red.r - Colors.green.r) * ratio, Colors.green.g + (Colors.red.g - Colors.green.g) * ratio, Colors.green.b + (Colors.red.b - Colors.green.b) * ratio, 1);
    }

    Layout.preferredWidth: 36
    Layout.preferredHeight: 36
    Layout.fillWidth: vertical
    Layout.fillHeight: !vertical

    // Keep the system monitor sampling while this gauge exists.
    Component.onCompleted: SystemResources.barConsumers++
    Component.onDestruction: SystemResources.barConsumers--

    HoverHandler {
        onHoveredChanged: root.isHovered = hovered
    }

    StyledRect {
        id: buttonBg
        variant: "bg"
        anchors.fill: parent
        enableShadow: root.layerEnabled

        topLeftRadius: root.startRadius
        topRightRadius: root.vertical ? root.startRadius : root.endRadius
        bottomLeftRadius: root.vertical ? root.endRadius : root.startRadius
        bottomRightRadius: root.endRadius

        Rectangle {
            anchors.fill: parent
            color: Styling.srItem("overprimary")
            opacity: root.isHovered ? 0.25 : 0
            radius: parent.radius ?? 0

            Behavior on opacity {
                enabled: Config.animDuration > 0
                NumberAnimation {
                    duration: Config.animDuration / 2
                }
            }
        }

        Item {
            id: progressCanvas
            anchors.centerIn: parent
            width: 32
            height: 32

            property real gapAngle: 45
            property real angle: (Math.max(0, Math.min(100, root.value)) / 100) * (360 - 2 * gapAngle)

            Canvas {
                id: canvas
                anchors.fill: parent
                antialiasing: true

                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    const cx = width / 2;
                    const cy = height / 2;
                    const r = 12;
                    const start = (Math.PI / 2) + (progressCanvas.gapAngle * Math.PI / 180);
                    const progress = progressCanvas.angle * Math.PI / 180;
                    const total = (360 - 2 * progressCanvas.gapAngle) * Math.PI / 180;

                    ctx.lineCap = "round";
                    ctx.lineWidth = 3;

                    ctx.strokeStyle = Colors.outlineVariant;
                    ctx.beginPath();
                    ctx.arc(cx, cy, r, start + progress, start + total, false);
                    ctx.stroke();

                    if (progressCanvas.angle > 0) {
                        ctx.strokeStyle = root.usageColor();
                        ctx.beginPath();
                        ctx.arc(cx, cy, r, start, start + progress, false);
                        ctx.stroke();
                    }
                }

                Connections {
                    target: progressCanvas
                    function onAngleChanged() {
                        canvas.requestPaint();
                    }
                }

                Connections {
                    target: Colors
                    function onLoaded() {
                        canvas.requestPaint();
                    }
                }
            }

            Behavior on angle {
                enabled: Config.animDuration > 0
                NumberAnimation {
                    duration: 400
                    easing.type: Easing.OutCubic
                }
            }
        }

        Text {
            anchors.centerIn: parent
            text: root.icon
            font.family: Icons.font
            font.pixelSize: 14
            color: Colors.overBackground
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            hoverEnabled: true
            onClicked: {
                const isActive = Visibilities.currentActiveModule === "dashboard";
                if (isActive && GlobalStates.dashboardCurrentTab === 2) {
                    Visibilities.setActiveModule("");
                    return;
                }
                GlobalStates.dashboardCurrentTab = 2;
                if (!isActive)
                    Visibilities.setActiveModule("dashboard");
            }
        }

        StyledToolTip {
            show: root.isHovered
            tooltipText: root.tooltipText
        }
    }
}
