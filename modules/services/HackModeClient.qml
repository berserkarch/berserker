import QtQuick
import Quickshell

pragma Singleton

Singleton {
    id: root

    property bool toggled: false
    // On because this is a virtual machine, not because the user chose it
    property bool automatic: false
    property bool initialized: false
    property int subHandle: -1

    function toggle() {
        BackendService.call("hackmode.toggle", {});
    }

    function setEnabled(value) {
        BackendService.call("hackmode.set", {enabled: value});
    }

    function update(state) {
        root.automatic = state.automatic === true;
        root.toggled = state.enabled === true;
    }

    Component.onCompleted: {
        root.subHandle = BackendService.addSubscription(["hackmode"], (service, data) => {
            if (service !== "hackmode.state" || !data) return;
            Qt.callLater(() => root.update(data));
        });
        BackendService.call("hackmode.get", {}, (result, error) => {
            if (!error && result)
                root.update(result);
            root.initialized = true;
        });
    }
}
