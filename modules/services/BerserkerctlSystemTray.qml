pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.modules.globals
import qs.modules.services

Singleton {
    id: root

    property list<var> items: []
    property bool ready: false

    // Quickshell's own StatusNotifier host

    function x11Item(id) {
        const values = SystemTray.items.values || [];
        for (let i = 0; i < values.length; i++)
            if (values[i].id === id) return values[i];
        return null;
    }

    function loadItemsX11() {
        const values = SystemTray.items.values || [];
        const mapped = [];
        for (let i = 0; i < values.length; i++) {
            const t = values[i];
            mapped.push({
                id: t.id,
                title: t.title || t.id,
                iconName: "",
                iconPath: t.icon || "",
                toolTipTitle: t.tooltipTitle || "",
                toolTip: t.tooltipDescription || "",
                menu: t.hasMenu,
                itemIsMenu: t.onlyMenu,
                hasMenu: t.hasMenu
            });
        }
        root.items = mapped;
        root.ready = true;
    }

    Connections {
        target: SystemTray.items
        function onValuesChanged() { root.loadItemsX11(); }
    }

    // Icons and titles change without the item list changing.
    Instantiator {
        model: SystemTray.items
        delegate: Connections {
            required property var modelData
            target: modelData
            function onIconChanged() { x11Refresh.restart(); }
            function onTitleChanged() { x11Refresh.restart(); }
            function onTooltipTitleChanged() { x11Refresh.restart(); }
        }
    }

    Timer {
        id: x11Refresh
        interval: 100
        onTriggered: root.loadItemsX11()
    }

    Component {
        id: openerComponent
        QsMenuOpener {}
    }

    Component {
        id: delayComponent
        Timer {
            property var fn: null
            running: true
            onTriggered: {
                if (fn) fn();
                destroy();
            }
        }
    }

    function later(ms, fn) {
        delayComponent.createObject(root, {interval: ms, fn: fn});
    }

    // Openers keep DBusMenu entries loaded; entries are clicked by path id.
    property var x11Openers: ({})
    property var x11Entries: ({})

    function buildMenuX11(trayId, opener, prefix) {
        const nodes = [];
        const children = opener && opener.children ? (opener.children.values || []) : [];
        for (let i = 0; i < children.length; i++) {
            const entry = children[i];
            const path = prefix + "/" + i;
            root.x11Entries[trayId + path] = entry;
            let sub = [];
            if (entry.hasChildren) {
                let childOpener = root.x11Openers[trayId + path];
                if (!childOpener) {
                    childOpener = openerComponent.createObject(root, {menu: entry});
                    root.x11Openers[trayId + path] = childOpener;
                }
                sub = root.buildMenuX11(trayId, childOpener, path);
            }
            nodes.push({
                id: path,
                label: (entry.text || "").replace(/_(?!_)/g, ""),
                iconPath: entry.icon || "",
                enabled: entry.enabled,
                type: entry.isSeparator ? "separator" : "standard",
                toggleType: entry.buttonType === QsMenuButtonType.CheckBox ? "checkmark" : (entry.buttonType === QsMenuButtonType.RadioButton ? "radio" : ""),
                toggleState: entry.checkState === Qt.Checked ? 1 : 0,
                children: sub
            });
        }
        return nodes;
    }

    function loadMenuX11(id, callback) {
        const item = root.x11Item(id);
        if (!item || !item.hasMenu) {
            if (callback) callback([], "no menu");
            return;
        }
        for (const key in root.x11Openers) {
            if (key.startsWith(id + "/") || key === id) {
                root.x11Openers[key].destroy();
                delete root.x11Openers[key];
            }
        }
        root.x11Openers[id] = openerComponent.createObject(root, {menu: item.menu});
        // DBusMenu layouts load asynchronously, one level at a time.
        let passes = 0;
        const pass = () => {
            const nodes = root.buildMenuX11(id, root.x11Openers[id], "");
            if (++passes < 3) {
                root.later(80, pass);
            } else if (callback) {
                callback(nodes, nodes.length > 0 ? "" : "empty menu");
            }
        };
        root.later(60, pass);
    }

    function loadItems(callback) {
        root.loadItemsX11();
        if (callback) callback(root.items, "");
    }

    function activate(id, callback) {
        root.x11Item(id)?.activate();
        if (callback) callback({ok: true}, "");
    }

    function secondaryActivate(id, callback) {
        root.x11Item(id)?.secondaryActivate();
        if (callback) callback({ok: true}, "");
    }

    function contextMenu(id, x, y, callback) {
        // Items without a DBusMenu get the secondary action instead.
        root.x11Item(id)?.secondaryActivate();
        if (callback) callback({ok: true}, "");
    }

    function scroll(id, delta, orientation) {
        root.x11Item(id)?.scroll(delta, orientation === "horizontal");
    }

    function loadMenu(id, callback) {
        root.loadMenuX11(id, callback);
    }

    function menuEvent(id, menuId, event) {
        root.x11Entries[id + menuId]?.triggered();
    }

    Component.onCompleted: {
        root.loadItems();
    }
}
