import QtQuick
import QtQuick.Effects
import qs.config

// The theme's shadow for a rounded box: put it behind the surface, with the
// same geometry and radii. It draws the soft edge directly, without a copy of
// the surface or a blur pass, so it stays cheap without 3D and doesn't depend
// on what changes inside the surface. Shadow.qml blurs a copy of the whole
// item on every change: only for small things that aren't boxes.
RectangularShadow {
    // Opacity of the surface: a translucent one casts a lighter shadow.
    property real strength: 1
    // How far it may reach in pixels, for windows with little room around
    // the surface.
    property real maxBlur: 32

    visible: !Config.hackMode && opacity > 0
    opacity: Config.theme.shadowOpacity * strength
    color: Config.resolveColor(Config.theme.shadowColor)
    offset: Qt.vector2d(Config.theme.shadowXOffset, Config.theme.shadowYOffset)
    blur: Math.min(maxBlur, Config.theme.shadowBlur * 32)
}
