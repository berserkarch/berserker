import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.modules.services
import qs.config
import qs.modules.bar.workspaces

import qs.modules.globals
import qs.modules.components
Item {
    id: root

    required property ShellScreen targetScreen

    readonly property alias frameEnabled: frameContent.frameEnabled
    readonly property alias baseThickness: frameContent.thickness
    // Fullscreen detection - scoped to this monitor so the effect only
    // applies to the screen that actually has the fullscreen window
    readonly property bool hasFullscreenWindow: CompositorData.monitorHasFullscreen(BerserkerctlService.monitorFor(targetScreen))
    readonly property alias actualFrameSize: frameContent.actualFrameSize
    readonly property int thickness: hasFullscreenWindow ? 0 : baseThickness

    readonly property alias innerRadius: frameContent.innerRadius
    readonly property bool containBar: Config.bar?.containBar ?? false

    readonly property string barPos: Config.bar?.position ?? "top"
    // Bar height is 44. Total size = Thickness (Outer) + Bar (44) + Thickness (Inner)
    readonly property int barExpansion: 44 + thickness
    readonly property int topThickness: hasFullscreenWindow ? 0 : (thickness + ((containBar && barPos === "top") ? barExpansion : 0))
    readonly property int bottomThickness: hasFullscreenWindow ? 0 : (thickness + ((containBar && barPos === "bottom") ? barExpansion : 0))
    readonly property int leftThickness: hasFullscreenWindow ? 0 : (thickness + ((containBar && barPos === "left") ? barExpansion : 0))
    readonly property int rightThickness: hasFullscreenWindow ? 0 : (thickness + ((containBar && barPos === "right") ? barExpansion : 0))

    Item {
        id: noInputRegion
        anchors.fill: parent
    }

    PanelWindow {
        id: topFrame
        screen: root.targetScreen
        visible: root.frameEnabled
        implicitHeight: root.topThickness
        height: root.topThickness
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
            WlrLayershell.namespace = "berserker:screenFrame:top";
            WlrLayershell.keyboardFocus = WlrKeyboardFocus.None;
        }
        Component.onCompleted: applyLayerShell()

        X11WindowHelper {
            stackLayer: X11Stacking.layerTop
        }

        // Always Normal mode, control zone size directly
        exclusionMode: (root.containBar && root.barPos === "top" && !root.hasFullscreenWindow) ? ExclusionMode.Normal : ExclusionMode.Ignore
        exclusiveZone: (root.containBar && root.barPos === "top" && !root.hasFullscreenWindow) ? root.topThickness : 0

        mask: Region {
            item: noInputRegion
        }
    }

    PanelWindow {
        id: bottomFrame
        screen: root.targetScreen
        visible: root.frameEnabled
        implicitHeight: root.bottomThickness
        height: root.bottomThickness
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
            WlrLayershell.namespace = "berserker:screenFrame:bottom";
            WlrLayershell.keyboardFocus = WlrKeyboardFocus.None;
        }
        Component.onCompleted: applyLayerShell()

        X11WindowHelper {
            stackLayer: X11Stacking.layerTop
        }

        exclusionMode: (root.containBar && root.barPos === "bottom" && !root.hasFullscreenWindow) ? ExclusionMode.Normal : ExclusionMode.Ignore
        exclusiveZone: (root.containBar && root.barPos === "bottom" && !root.hasFullscreenWindow) ? root.bottomThickness : 0

        mask: Region {
            item: noInputRegion
        }
    }

    PanelWindow {
        id: leftFrame
        screen: root.targetScreen
        visible: root.frameEnabled
        implicitWidth: root.leftThickness
        width: root.leftThickness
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
            WlrLayershell.namespace = "berserker:screenFrame:left";
            WlrLayershell.keyboardFocus = WlrKeyboardFocus.None;
        }
        Component.onCompleted: applyLayerShell()

        X11WindowHelper {
            stackLayer: X11Stacking.layerTop
        }

        // The reservation handles the full width (thickness + bar)
        exclusionMode: (!root.hasFullscreenWindow && (root.containBar && root.barPos === "left")) ? ExclusionMode.Normal : ExclusionMode.Ignore
        exclusiveZone: (!root.hasFullscreenWindow && (root.containBar && root.barPos === "left")) ? root.leftThickness : 0

        mask: Region {
            item: noInputRegion
        }
    }

    PanelWindow {
        id: rightFrame
        screen: root.targetScreen
        visible: root.frameEnabled
        implicitWidth: root.rightThickness
        width: root.rightThickness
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
            WlrLayershell.namespace = "berserker:screenFrame:right";
            WlrLayershell.keyboardFocus = WlrKeyboardFocus.None;
        }
        Component.onCompleted: applyLayerShell()

        X11WindowHelper {
            stackLayer: X11Stacking.layerTop
        }

        exclusionMode: (!root.hasFullscreenWindow && (root.containBar && root.barPos === "right")) ? ExclusionMode.Normal : ExclusionMode.Ignore
        exclusiveZone: (!root.hasFullscreenWindow && (root.containBar && root.barPos === "right")) ? root.rightThickness : 0

        mask: Region {
            item: noInputRegion
        }
    }

    PanelWindow {
        id: frameOverlay
        screen: root.targetScreen
        visible: root.frameEnabled
        color: "transparent"
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        // Layer-shell settings only exist on Wayland: declaring them on X11
        // aborts the window's setup (see Platform.qml).
        function applyLayerShell() {
            if (!Platform.isWayland)
                return;
            WlrLayershell.layer = WlrLayer.Top;
            WlrLayershell.namespace = "berserker:screenFrame:overlay";
            WlrLayershell.keyboardFocus = WlrKeyboardFocus.None;
        }
        Component.onCompleted: applyLayerShell()

        X11WindowHelper {
            stackLayer: X11Stacking.layerTop
        }
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        mask: Region {
            item: noInputRegion
        }

        ScreenFrameContent {
            id: frameContent
            anchors.fill: parent
            targetScreen: root.targetScreen
        }
    }
}
