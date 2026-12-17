pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.modules.services
import qs.modules.components
import qs.modules.theme
import qs.modules.globals
import qs.config

// Bar button with the number of pending package updates (official repos and
// AUR). Its popup lists them and can start an upgrade in a terminal.
Item {
    id: root

    required property var bar

    property bool vertical: bar.orientation === "vertical"
    property bool isHovered: false
    property bool layerEnabled: true

    property real radius: 0
    property real startRadius: radius
    property real endRadius: radius

    readonly property bool popupOpen: updatesPopup.isOpen
    readonly property bool upToDate: PackageUpdates.checked && PackageUpdates.count === 0
    readonly property string buttonIcon: upToDate ? Icons.accept : Icons.arrowFatLinesUp
    readonly property string countText: !PackageUpdates.checked ? "…" : String(PackageUpdates.count)

    // Flat list for the popup: section headers followed by their packages.
    readonly property var rows: {
        const out = [];
        if (PackageUpdates.repoCount > 0) {
            out.push({header: true, title: "Repositories", count: PackageUpdates.repoCount});
            for (const p of PackageUpdates.repoUpdates)
                out.push({header: false, name: p.name, from: p.from, to: p.to, aur: false});
        }
        // AUR: every installed AUR package, updates first.
        const aurNames = PackageUpdates.aurUpdates.map(p => p.name);
        const aurCurrent = PackageUpdates.aurInstalled.filter(p => aurNames.indexOf(p.name) === -1);
        if (PackageUpdates.aurCount > 0 || aurCurrent.length > 0) {
            out.push({header: true, title: "AUR", count: PackageUpdates.aurCount,
                      note: PackageUpdates.aurCount > 0 ? "" : "up to date"});
            for (const p of PackageUpdates.aurUpdates)
                out.push({header: false, name: p.name, from: p.from, to: p.to, aur: true, current: false});
            for (const p of aurCurrent)
                out.push({header: false, name: p.name, from: p.version, to: "", aur: true, current: true});
        }
        return out;
    }

    function timeAgo(date) {
        const s = Math.max(0, Math.round((Date.now() - date.getTime()) / 1000));
        if (s < 60) return "just now";
        if (s < 3600) return Math.floor(s / 60) + " min ago";
        return Math.floor(s / 3600) + " h ago";
    }

    Layout.preferredWidth: vertical ? 36 : buttonRow.implicitWidth + 20
    Layout.preferredHeight: vertical ? buttonColumn.implicitHeight + 16 : 36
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

        Row {
            id: buttonRow
            visible: !root.vertical
            anchors.centerIn: parent
            spacing: 6

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.buttonIcon
                font.family: Icons.font
                font.pixelSize: 16
                color: root.popupOpen ? buttonBg.item : (root.upToDate ? Colors.green : Colors.primary)
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.upToDate
                text: root.countText
                font.family: Config.theme.font
                font.pixelSize: Config.theme.fontSize
                font.bold: true
                color: root.popupOpen ? buttonBg.item : Colors.overBackground
            }
        }

        Column {
            id: buttonColumn
            visible: root.vertical
            anchors.centerIn: parent
            spacing: 2

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.buttonIcon
                font.family: Icons.font
                font.pixelSize: 16
                color: root.popupOpen ? buttonBg.item : (root.upToDate ? Colors.green : Colors.primary)
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !root.upToDate
                text: root.countText
                font.family: Config.theme.font
                font.pixelSize: Config.theme.fontSize - 2
                font.bold: true
                color: root.popupOpen ? buttonBg.item : Colors.overBackground
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            hoverEnabled: true
            onClicked: {
                if (!updatesPopup.isOpen)
                    PackageUpdates.checkIfStale();
                updatesPopup.toggle();
            }
        }

        StyledToolTip {
            show: root.isHovered && !root.popupOpen
            tooltipText: !PackageUpdates.checked ? "Checking for updates…"
                : root.upToDate ? "System is up to date"
                : PackageUpdates.count + " updates (" + PackageUpdates.repoCount + " repo, " + PackageUpdates.aurCount + " AUR)"
        }
    }

    // ---- popup ----

    BarPopup {
        id: updatesPopup
        anchorItem: buttonBg
        bar: root.bar

        contentWidth: 380
        contentHeight: mainColumn.implicitHeight + updatesPopup.popupPadding * 2

        ColumnLayout {
            id: mainColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 4

            // Summary
            StyledRect {
                Layout.fillWidth: true
                Layout.preferredHeight: 60
                variant: "common"
                enableShadow: false
                radius: Styling.radius(0)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 8
                    spacing: 12

                    Text {
                        text: root.buttonIcon
                        font.family: Icons.font
                        font.pixelSize: 24
                        color: root.upToDate ? Colors.green : Colors.primary
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: !PackageUpdates.checked ? "Checking for updates…"
                                : root.upToDate ? "System is up to date"
                                : PackageUpdates.count + (PackageUpdates.count === 1 ? " update available" : " updates available")
                            font.family: Styling.defaultFont
                            font.pixelSize: Styling.fontSize(0)
                            font.bold: true
                            color: Colors.overBackground
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: PackageUpdates.checking ? "Checking…"
                                : PackageUpdates.error !== "" ? PackageUpdates.error
                                : !PackageUpdates.checked ? ""
                                : PackageUpdates.repoCount + " repo · " + PackageUpdates.aurCount + " AUR"
                                  + (PackageUpdates.aurHelperFound ? "" : " (no yay/paru)")
                                  + " · checked " + root.timeAgo(PackageUpdates.lastChecked)
                            font.family: Styling.defaultFont
                            font.pixelSize: Styling.fontSize(-1)
                            color: PackageUpdates.error !== "" ? Colors.red : Colors.overBackground
                            opacity: 0.8
                            elide: Text.ElideRight
                        }
                    }

                    // Refresh
                    StyledRect {
                        id: refreshButton
                        property bool hovered: false
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 36
                        variant: hovered ? "focus" : "internalbg"
                        enableShadow: false
                        radius: Styling.radius(-2)

                        Text {
                            id: refreshIcon
                            anchors.centerIn: parent
                            text: Icons.sync
                            font.family: Icons.font
                            font.pixelSize: 16
                            color: refreshButton.item

                            RotationAnimation on rotation {
                                running: PackageUpdates.checking
                                loops: Animation.Infinite
                                from: 0
                                to: 360
                                duration: 1000
                                onStopped: refreshIcon.rotation = 0
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: refreshButton.hovered = true
                            onExited: refreshButton.hovered = false
                            onClicked: PackageUpdates.check()
                        }
                    }
                }
            }

            // Package list
            ListView {
                id: packageList
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(contentHeight, 360)
                visible: root.rows.length > 0
                clip: true
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                model: root.rows

                ScrollBar.vertical: ScrollBar {
                    policy: packageList.contentHeight > packageList.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                }

                delegate: Item {
                    id: rowItem
                    required property var modelData
                    width: packageList.width
                    height: modelData.header ? 30 : 34

                    // Section header
                    Text {
                        visible: rowItem.modelData.header
                        anchors.left: parent.left
                        anchors.leftMargin: 4
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4
                        text: rowItem.modelData.header ? rowItem.modelData.title + " · " + (rowItem.modelData.note || rowItem.modelData.count) : ""
                        font.family: Styling.defaultFont
                        font.pixelSize: Styling.fontSize(-1)
                        font.bold: true
                        color: Colors.overBackground
                        opacity: 0.7
                    }

                    // Package row
                    StyledRect {
                        visible: !rowItem.modelData.header
                        anchors.fill: parent
                        variant: "common"
                        enableShadow: false
                        radius: Styling.radius(-2)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                text: rowItem.modelData.name || ""
                                font.family: Config.theme.monoFont
                                font.pixelSize: Styling.fontSize(-1)
                                font.bold: true
                                color: Colors.overBackground
                                opacity: rowItem.modelData.current ? 0.7 : 1
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.maximumWidth: 200
                                text: rowItem.modelData.current ? (rowItem.modelData.from || "") : (rowItem.modelData.from || "") + "  →  " + (rowItem.modelData.to || "")
                                font.family: Config.theme.monoFont
                                font.pixelSize: Styling.fontSize(-2)
                                color: rowItem.modelData.current ? Colors.outline : (rowItem.modelData.aur ? Colors.secondary : Colors.primary)
                                elide: Text.ElideLeft
                            }
                        }
                    }
                }
            }

            // Upgrade
            StyledRect {
                id: upgradeButton
                property bool hovered: false
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                visible: PackageUpdates.count > 0
                variant: hovered ? "primaryfocus" : "primary"
                enableShadow: false
                radius: Styling.radius(0)

                Row {
                    anchors.centerIn: parent
                    spacing: 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Icons.terminalWindow
                        font.family: Icons.font
                        font.pixelSize: 16
                        color: upgradeButton.item
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Update in terminal (" + (PackageUpdates.aurHelper !== "" ? PackageUpdates.aurHelper : "pacman") + " -Syu)"
                        font.family: Styling.defaultFont
                        font.pixelSize: Styling.fontSize(0)
                        font.bold: true
                        color: upgradeButton.item
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: upgradeButton.hovered = true
                    onExited: upgradeButton.hovered = false
                    onClicked: {
                        updatesPopup.close();
                        PackageUpdates.upgradeInTerminal();
                    }
                }
            }
        }
    }
}
