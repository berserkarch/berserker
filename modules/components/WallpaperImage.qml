import QtQuick
import QtQuick.Effects

// The wallpaper as a still image inside the shell (lock screen, overview
// workspaces). The desktop wallpaper itself is drawn by feh or awww; for an
// animated GIF, callers pass the still frame from
// wallpaperManager.getLockscreenFramePath().
Item {
    id: root
    property string source: ""
    property real radius: 0

    Item {
        anchors.fill: parent
        layer.enabled: root.radius > 0
        layer.effect: MultiEffect {
            maskEnabled: true
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
            maskSource: ShaderEffectSource {
                sourceItem: Rectangle {
                    width: root.width
                    height: root.height
                    radius: root.radius
                }
            }
        }

        Image {
            anchors.fill: parent
            source: root.source
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
            mipmap: true
        }
    }
}
