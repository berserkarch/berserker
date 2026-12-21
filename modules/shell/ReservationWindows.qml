import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.modules.globals
import qs.modules.services
import qs.modules.components

Item {
    id: root

    required property ShellScreen screen

    // These properties are bound from shell.qml
    property bool barEnabled: true
    property string barPosition: "top"
    property bool barPinned: true
    property int barSize: 0
    property int barOuterMargin: 0
    property bool containBar: false

    property bool dockEnabled: true
    property string dockPosition: "bottom"
    property bool dockPinned: true
    property int dockHeight: 0

    property bool frameEnabled: false
    property int frameThickness: 6

    readonly property int actualFrameSize: frameEnabled ? frameThickness : 0

    // i3 (X11) has no side docks: reserve left/right space with i3's own
    // gaps. Gaps apply to every workspace, so only the first screen's
    // reservation drives them; changes are applied as deltas so the user's
    // configured outer gaps are kept. xfwm4 takes side docks' struts
    // (the left/right windows below); other X11 window managers get no
    // side reservation.
    readonly property bool manageI3Gaps: Platform.isX11 && X11Wm.isI3 && Quickshell.screens.length > 0 && root.screen === Quickshell.screens[0]
    property var appliedI3Gaps: ({ left: 0, right: 0 })

    function applyI3Gap(side, zone) {
        const target = root.manageI3Gaps ? Math.max(0, zone) : 0;
        const delta = target - (root.appliedI3Gaps[side] || 0);
        if (delta === 0)
            return;
        Quickshell.execDetached(["i3-msg", "-q", "gaps", side, "all", delta > 0 ? "plus" : "minus", String(Math.abs(delta))]);
        const next = Object.assign({}, root.appliedI3Gaps);
        next[side] = target;
        root.appliedI3Gaps = next;
    }

    readonly property int leftZone: leftWindow.exclusiveZone
    readonly property int rightZone: rightWindow.exclusiveZone
    onLeftZoneChanged: applyI3Gap("left", leftZone)
    onRightZoneChanged: applyI3Gap("right", rightZone)
    onManageI3GapsChanged: {
        applyI3Gap("left", leftZone);
        applyI3Gap("right", rightZone);
    }
    Component.onCompleted: {
        applyI3Gap("left", leftZone);
        applyI3Gap("right", rightZone);
    }
    Component.onDestruction: {
        applyI3Gap("left", 0);
        applyI3Gap("right", 0);
    }

    Item {
        id: noInputRegion
        width: 0
        height: 0
        visible: false
    }

    PanelWindow {
        id: topWindow
        screen: root.screen
        // X11: i3 maps this dock window over the bar when it is shown again
        // (pin toggled), and it then takes the bar's clicks. Put Berserker's
        // panels back on top whenever it appears or changes size.
        onVisibleChanged: if (Platform.isX11) X11Stacking.schedule()
        onImplicitHeightChanged: if (Platform.isX11) X11Stacking.schedule()
        // i3 reserves a dock's full height, so a 1px placeholder would
        // reserve a stray 1px strip on X11.
        visible: !Platform.isX11 || exclusiveZone > 0
        implicitHeight: Math.max(1, exclusiveZone)
        color: "transparent"
        anchors {
            left: true
            right: true
            top: true
        }
        // Layer-shell settings only exist on Wayland: declaring them on X11
        // aborts the window's setup (see Platform.qml).
        function applyLayerShell() {
            if (!Platform.isWayland)
                return;
            WlrLayershell.layer = WlrLayer.Top;
            WlrLayershell.namespace = "berserker:reservation:top";
            WlrLayershell.keyboardFocus = WlrKeyboardFocus.None;
        }
        Component.onCompleted: applyLayerShell()
        
        exclusiveZone: {
            if (!Config.barReady) return 0;
            let zone = actualFrameSize;
            if (barEnabled && barPosition === "top" && barPinned) {
                zone += barSize + barOuterMargin;
                if (containBar && frameEnabled) zone += actualFrameSize;
            }
            if (dockEnabled && dockPosition === "top" && dockPinned) zone += dockHeight;
            return zone;
        }
        exclusionMode: exclusiveZone > 0 ? ExclusionMode.Normal : ExclusionMode.Ignore

        mask: Region {
            item: noInputRegion
        }
    }

    PanelWindow {
        id: bottomWindow
        screen: root.screen
        // X11: i3 maps this dock window over the bar when it is shown again
        // (pin toggled), and it then takes the bar's clicks. Put Berserker's
        // panels back on top whenever it appears or changes size.
        onVisibleChanged: if (Platform.isX11) X11Stacking.schedule()
        onImplicitHeightChanged: if (Platform.isX11) X11Stacking.schedule()
        // i3 reserves a dock's full height, so a 1px placeholder would
        // reserve a stray 1px strip on X11.
        visible: !Platform.isX11 || exclusiveZone > 0
        implicitHeight: Math.max(1, exclusiveZone)
        color: "transparent"
        anchors {
            left: true
            right: true
            bottom: true
        }
        // Layer-shell settings only exist on Wayland: declaring them on X11
        // aborts the window's setup (see Platform.qml).
        function applyLayerShell() {
            if (!Platform.isWayland)
                return;
            WlrLayershell.layer = WlrLayer.Top;
            WlrLayershell.namespace = "berserker:reservation:bottom";
            WlrLayershell.keyboardFocus = WlrKeyboardFocus.None;
        }
        Component.onCompleted: applyLayerShell()

        exclusiveZone: {
            if (!Config.barReady) return 0;
            let zone = actualFrameSize;
            if (barEnabled && barPosition === "bottom" && barPinned) {
                zone += barSize + barOuterMargin;
                if (containBar && frameEnabled) zone += actualFrameSize;
            }
            if (dockEnabled && dockPosition === "bottom" && dockPinned) zone += dockHeight;
            return zone;
        }
        exclusionMode: exclusiveZone > 0 ? ExclusionMode.Normal : ExclusionMode.Ignore

        mask: Region {
            item: noInputRegion
        }
    }

    PanelWindow {
        id: leftWindow
        screen: root.screen
        // i3 only docks at the top and bottom; a full-height side dock would
        // take the whole screen. On i3 the zone goes to i3 gaps instead;
        // xfwm4 honours a side dock's strut like a top or bottom one.
        visible: !Platform.isX11 || (X11Wm.isXfwm && exclusiveZone > 0)
        implicitWidth: Math.max(1, exclusiveZone)
        color: "transparent"
        anchors {
            top: true
            bottom: true
            left: true
        }
        // Layer-shell settings only exist on Wayland: declaring them on X11
        // aborts the window's setup (see Platform.qml).
        function applyLayerShell() {
            if (!Platform.isWayland)
                return;
            WlrLayershell.layer = WlrLayer.Top;
            WlrLayershell.namespace = "berserker:reservation:left";
            WlrLayershell.keyboardFocus = WlrKeyboardFocus.None;
        }
        Component.onCompleted: applyLayerShell()

        exclusiveZone: {
            if (!Config.barReady) return 0;
            let zone = actualFrameSize;
            if (barEnabled && barPosition === "left" && barPinned) {
                zone += barSize + barOuterMargin;
                if (containBar && frameEnabled) zone += actualFrameSize;
            }
            if (dockEnabled && dockPosition === "left" && dockPinned) zone += dockHeight;
            return zone;
        }
        exclusionMode: exclusiveZone > 0 ? ExclusionMode.Normal : ExclusionMode.Ignore

        mask: Region {
            item: noInputRegion
        }
    }

    PanelWindow {
        id: rightWindow
        screen: root.screen
        // i3 only docks at the top and bottom; a full-height side dock would
        // take the whole screen. On i3 the zone goes to i3 gaps instead;
        // xfwm4 honours a side dock's strut like a top or bottom one.
        visible: !Platform.isX11 || (X11Wm.isXfwm && exclusiveZone > 0)
        implicitWidth: Math.max(1, exclusiveZone)
        color: "transparent"
        anchors {
            top: true
            bottom: true
            right: true
        }
        // Layer-shell settings only exist on Wayland: declaring them on X11
        // aborts the window's setup (see Platform.qml).
        function applyLayerShell() {
            if (!Platform.isWayland)
                return;
            WlrLayershell.layer = WlrLayer.Top;
            WlrLayershell.namespace = "berserker:reservation:right";
            WlrLayershell.keyboardFocus = WlrKeyboardFocus.None;
        }
        Component.onCompleted: applyLayerShell()

        exclusiveZone: {
            if (!Config.barReady) return 0;
            let zone = actualFrameSize;
            if (barEnabled && barPosition === "right" && barPinned) {
                zone += barSize + barOuterMargin;
                if (containBar && frameEnabled) zone += actualFrameSize;
            }
            if (dockEnabled && dockPosition === "right" && dockPinned) zone += dockHeight;
            return zone;
        }
        exclusionMode: exclusiveZone > 0 ? ExclusionMode.Normal : ExclusionMode.Ignore

        mask: Region {
            item: noInputRegion
        }
    }
}
