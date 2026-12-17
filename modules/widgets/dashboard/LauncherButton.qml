import QtQuick
import qs.modules.globals
import qs.modules.services
import qs.config
import qs.modules.components
import qs.modules.theme

ToggleButton {
    buttonIcon: Config.bar.launcherIcon || Qt.resolvedUrl("../../../assets/berserker/berserker-icon.svg").toString().replace("file://", "")
    iconTint: Config.bar.launcherIconTint
    iconFullTint: Config.bar.launcherIconFullTint
    // A Colors.* name such as "primary"; empty keeps the default tint color.
    iconTintColor: Config.bar.launcherIconTintColor && Colors[Config.bar.launcherIconTintColor] !== undefined ? Colors[Config.bar.launcherIconTintColor] : undefined
    iconSize: Config.bar.launcherIconSize
    tooltipText: I18n.t("bar.tooltip.launcher")

    onToggle: function () {
        if (GlobalStates.launcherOpen) {
            GlobalStates.clearLauncherState();
            Visibilities.setActiveModule("");
        } else {
            GlobalStates.clearLauncherState();
            Visibilities.setActiveModule("launcher");
        }
    }
}
