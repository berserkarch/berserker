pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.modules.services
import qs.modules.components
import qs.modules.theme
import qs.modules.globals
import qs.config

// Bar button showing the connection type (ethernet / Wi-Fi strength /
// offline). Its popup shows the active connection and every interface
// address: ethernet, Wi-Fi, VPN tunnels, Docker and VM bridges. Clicking an
// address copies it.
Item {
    id: root

    required property var bar

    property bool vertical: bar.orientation === "vertical"
    property bool isHovered: false
    property bool layerEnabled: true

    property real radius: 0
    property real startRadius: radius
    property real endRadius: radius

    readonly property bool popupOpen: networkPopup.isOpen
    readonly property bool connected: NetworkService.ethernet || (NetworkService.wifi && NetworkService.networkName !== "")

    readonly property string connectionIcon: NetworkService.ethernet ? Icons.ethernet
        : (NetworkService.wifi && NetworkService.networkName !== "") ? NetworkService.wifiIconForStrength(NetworkService.networkStrength)
        : Icons.wifiX
    readonly property string connectionLabel: NetworkService.ethernet ? "Ethernet"
        : (NetworkService.wifi && NetworkService.networkName !== "") ? "Wi-Fi"
        : "Disconnected"

    // ---- interface data (ip -j) ----

    // [{name, kind, up, family, address, prefix}]
    property var addresses: []
    property string defaultDevice: ""
    property string gateway: ""
    property string dns: ""
    property string copiedAddress: ""

    readonly property string defaultIpv4: {
        for (const a of root.addresses)
            if (a.name === root.defaultDevice && a.family === "inet")
                return a.address + "/" + a.prefix;
        return "";
    }

    function kindOf(name) {
        if (/^(en|eth)/.test(name)) return "Ethernet";
        if (/^(wl|wlan)/.test(name)) return "Wi-Fi";
        if (/^(tun|tap|wg|ppp|tailscale|nordlynx|proton|ipsec|vpn)/.test(name)) return "VPN";
        if (/^(docker|br-|veth)/.test(name)) return "Docker";
        if (/^(virbr|vnet|vmnet|vboxnet|lxc|lxd|incus)/.test(name)) return "VM";
        return "Other";
    }

    function iconFor(kind) {
        switch (kind) {
        case "Ethernet": return Icons.ethernet;
        case "Wi-Fi": return Icons.wifiHigh;
        case "VPN": return Icons.vpn;
        case "Docker":
        case "VM": return Icons.cube;
        default: return Icons.globe;
        }
    }

    // Prints `ip -j addr`, `ip -j route show default` and the default
    // device's DNS servers, one per line.
    readonly property string infoScript: `
ip -j addr 2>/dev/null || echo '[]'
route=$(ip -j route show default 2>/dev/null); echo "\${route:-[]}"
dev=$(printf '%s' "$route" | sed -n 's/.*"dev":"\\([^"]*\\)".*/\\1/p' | head -n1)
[ -n "$dev" ] && nmcli -t -g IP4.DNS device show "$dev" 2>/dev/null | tr '|\\n' '  '
echo`

    Process {
        id: infoProc
        command: ["sh", "-c", root.infoScript]
        stdout: StdioCollector {
            onStreamFinished: root.applyInfo(this.text)
        }
    }

    function refresh() {
        if (!infoProc.running)
            infoProc.running = true;
    }

    function applyInfo(text) {
        const lines = text.split("\n");
        let ifaces = [], routes = [];
        try { ifaces = JSON.parse(lines[0] || "[]"); } catch (e) {}
        try { routes = JSON.parse(lines[1] || "[]"); } catch (e) {}

        const list = [];
        for (const i of ifaces) {
            if (!i || i.ifname === "lo" || (i.flags || []).indexOf("LOOPBACK") !== -1)
                continue;
            const up = i.operstate === "UP" || i.operstate === "UNKNOWN" && (i.flags || []).indexOf("UP") !== -1;
            for (const a of (i.addr_info || [])) {
                // Link-local IPv6 (fe80::) is on every interface and rarely useful.
                if (a.family === "inet6" && a.scope === "link")
                    continue;
                list.push({
                    name: i.ifname,
                    kind: root.kindOf(i.ifname),
                    up: up,
                    family: a.family,
                    address: a.local,
                    prefix: a.prefixlen
                });
            }
        }
        // Default device first, then by kind, then name; IPv4 before IPv6.
        const order = ["Ethernet", "Wi-Fi", "VPN", "Docker", "VM", "Other"];
        const def = routes.length > 0 ? (routes[0].dev || "") : "";
        list.sort((x, y) => (y.name === def) - (x.name === def)
            || order.indexOf(x.kind) - order.indexOf(y.kind)
            || x.name.localeCompare(y.name)
            || (x.family === "inet" ? -1 : 1) - (y.family === "inet" ? -1 : 1));

        root.addresses = list;
        root.defaultDevice = def;
        root.gateway = routes.length > 0 ? (routes[0].gateway || "") : "";
        root.dns = (lines.slice(2).join(" ").trim()).replace(/\s+/g, ", ");
    }

    function copyAddress(address) {
        BackendService.call("clipboard.copyText", {text: address});
        root.copiedAddress = address;
        copiedTimer.restart();
    }

    Timer {
        id: copiedTimer
        interval: 1500
        onTriggered: root.copiedAddress = ""
    }

    // Keep the list fresh while the popup is open; VPNs and containers come
    // and go without NetworkManager knowing.
    Timer {
        interval: 3000
        repeat: true
        running: root.popupOpen
        onTriggered: root.refresh()
    }

    Connections {
        target: NetworkService
        function onEthernetChanged() { root.refresh(); }
        function onWifiChanged() { root.refresh(); }
        function onNetworkNameChanged() { root.refresh(); }
    }

    Component.onCompleted: refresh()

    Layout.preferredWidth: 36
    Layout.preferredHeight: 36
    Layout.fillWidth: vertical
    Layout.fillHeight: !vertical

    HoverHandler {
        onHoveredChanged: root.isHovered = hovered
    }

    // ---- bar button ----

    StyledRect {
        id: buttonBg
        variant: root.popupOpen ? "primary" : "bg"
        anchors.fill: parent
        enableShadow: root.layerEnabled

        topLeftRadius: root.startRadius
        topRightRadius: root.vertical ? root.startRadius : root.endRadius
        bottomLeftRadius: root.vertical ? root.endRadius : root.startRadius
        bottomRightRadius: root.endRadius

        Rectangle {
            anchors.fill: parent
            color: Styling.srItem("overprimary")
            opacity: root.popupOpen ? 0 : (root.isHovered ? 0.25 : 0)
            radius: parent.radius ?? 0

            Behavior on opacity {
                enabled: Config.animDuration > 0
                NumberAnimation {
                    duration: Config.animDuration / 2
                }
            }
        }

        Text {
            anchors.centerIn: parent
            text: root.connectionIcon
            font.family: Icons.font
            font.pixelSize: 18
            color: root.popupOpen ? buttonBg.item : (root.connected ? Colors.overBackground : Colors.red)
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            hoverEnabled: true
            onClicked: {
                root.refresh();
                networkPopup.toggle();
            }
        }

        StyledToolTip {
            show: root.isHovered && !root.popupOpen
            tooltipText: root.connected ? root.connectionLabel + ": " + NetworkService.networkName : "Disconnected"
        }
    }

    // ---- popup ----

    BarPopup {
        id: networkPopup
        anchorItem: buttonBg
        bar: root.bar

        contentWidth: 360
        contentHeight: mainColumn.implicitHeight + networkPopup.popupPadding * 2

        ColumnLayout {
            id: mainColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 4

            // Active connection
            StyledRect {
                Layout.fillWidth: true
                Layout.preferredHeight: 60
                variant: "common"
                enableShadow: false
                radius: Styling.radius(0)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 12

                    Text {
                        text: root.connectionIcon
                        font.family: Icons.font
                        font.pixelSize: 24
                        color: root.connected ? Colors.primary : Colors.red
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: root.connectionLabel
                            font.family: Styling.defaultFont
                            font.pixelSize: Styling.fontSize(0)
                            font.bold: true
                            color: Colors.overBackground
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.connected ? NetworkService.networkName : "No active connection"
                            font.family: Styling.defaultFont
                            font.pixelSize: Styling.fontSize(-1)
                            color: Colors.overBackground
                            opacity: 0.8
                            elide: Text.ElideRight
                        }
                    }

                    Text {
                        visible: !NetworkService.ethernet && NetworkService.wifi && root.connected
                        text: NetworkService.networkStrength + "%"
                        font.family: Styling.defaultFont
                        font.pixelSize: Styling.fontSize(2)
                        font.bold: true
                        color: Colors.primary
                        opacity: 0.8
                    }
                }
            }

            // Details of the default route
            StyledRect {
                Layout.fillWidth: true
                Layout.preferredHeight: detailsColumn.implicitHeight + 16
                visible: root.defaultDevice !== ""
                variant: "common"
                enableShadow: false
                radius: Styling.radius(0)

                ColumnLayout {
                    id: detailsColumn
                    anchors.fill: parent
                    anchors.margins: 8
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 4

                    Repeater {
                        model: [
                            {label: "Interface", value: root.defaultDevice},
                            {label: "IPv4", value: root.defaultIpv4},
                            {label: "Gateway", value: root.gateway},
                            {label: "DNS", value: root.dns}
                        ].filter(row => row.value !== "")

                        delegate: RowLayout {
                            id: detailRow
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: detailRow.modelData.label
                                font.family: Styling.defaultFont
                                font.pixelSize: Styling.fontSize(-1)
                                color: Colors.overBackground
                                opacity: 0.7
                                Layout.preferredWidth: 72
                            }

                            Text {
                                Layout.fillWidth: true
                                text: detailRow.modelData.value
                                font.family: Config.theme.monoFont
                                font.pixelSize: Styling.fontSize(-1)
                                color: Colors.overBackground
                                horizontalAlignment: Text.AlignRight
                                elide: Text.ElideLeft
                            }
                        }
                    }
                }
            }

            // All addresses
            Text {
                Layout.topMargin: 4
                Layout.leftMargin: 4
                text: "Addresses · click to copy"
                font.family: Styling.defaultFont
                font.pixelSize: Styling.fontSize(-1)
                font.bold: true
                color: Colors.overBackground
                opacity: 0.7
            }

            Text {
                Layout.leftMargin: 4
                visible: root.addresses.length === 0
                text: "No addresses"
                font.family: Styling.defaultFont
                font.pixelSize: Styling.fontSize(-1)
                color: Colors.overBackground
                opacity: 0.6
            }

            Repeater {
                model: root.addresses

                delegate: StyledRect {
                    id: addressRow
                    required property var modelData
                    property bool rowHovered: false
                    readonly property bool justCopied: root.copiedAddress === modelData.address

                    Layout.fillWidth: true
                    Layout.preferredHeight: 44
                    variant: rowHovered ? "focus" : "common"
                    enableShadow: false
                    radius: Styling.radius(0)
                    opacity: modelData.up ? 1 : 0.6

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 10

                        Text {
                            text: root.iconFor(addressRow.modelData.kind)
                            font.family: Icons.font
                            font.pixelSize: 18
                            color: addressRow.modelData.name === root.defaultDevice ? Colors.primary : addressRow.item
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            Text {
                                Layout.fillWidth: true
                                text: addressRow.modelData.address + "/" + addressRow.modelData.prefix
                                font.family: Config.theme.monoFont
                                font.pixelSize: Styling.fontSize(-1)
                                font.bold: true
                                color: addressRow.item
                                elide: Text.ElideMiddle
                            }

                            Text {
                                Layout.fillWidth: true
                                text: addressRow.modelData.name + " · " + addressRow.modelData.kind
                                    + (addressRow.modelData.family === "inet6" ? " · IPv6" : "")
                                    + (addressRow.modelData.up ? "" : " · down")
                                font.family: Styling.defaultFont
                                font.pixelSize: Styling.fontSize(-2)
                                color: addressRow.item
                                opacity: 0.7
                                elide: Text.ElideRight
                            }
                        }

                        Text {
                            text: addressRow.justCopied ? Icons.accept : Icons.copy
                            font.family: Icons.font
                            font.pixelSize: 14
                            color: addressRow.justCopied ? Colors.green : addressRow.item
                            opacity: addressRow.rowHovered || addressRow.justCopied ? 1 : 0.4
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: addressRow.rowHovered = true
                        onExited: addressRow.rowHovered = false
                        onClicked: root.copyAddress(addressRow.modelData.address)
                    }
                }
            }
        }
    }
}
