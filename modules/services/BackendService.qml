import QtQuick
import Quickshell

pragma Singleton

// BackendService is the shell's one entry point for its "<service>.<method>"
// calls and service events. LocalBackend answers them by wrapping existing
// tools (and the Local* services it routes to); there is no daemon.
//
// Usage:
//   BackendService.call("weather.get", {location: ""}, (result, error) => {...});
//   const handle = BackendService.addSubscription(["recorder"], (event, data) => {...});
//   BackendService.setSubscriptionActive(handle, false); // pause
//   BackendService.removeSubscription(handle);
Singleton {
    id: root

    property int nextSubId: 1

    function call(method, params, callback) {
        LocalBackend.call(method, params || {}, callback);
    }

    function notify(method, params) {
        root.call(method, params, undefined);
    }

    // Returns an integer handle.
    function addSubscription(services, callback) {
        const key = root.nextSubId++;
        LocalBackend.subscribe(key, services, callback);
        return key;
    }

    function setSubscriptionActive(key, active) {
        LocalBackend.setSubscriptionActive(key, active);
    }

    function removeSubscription(key) {
        LocalBackend.unsubscribe(key);
    }
}
