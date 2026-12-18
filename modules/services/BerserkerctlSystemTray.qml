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

    // ---- X11: Quickshell's own StatusNotifier host ----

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
        target: Platform.standalone ? SystemTray.items : null
        function onValuesChanged() { root.loadItemsX11(); }
    }

    // Icons and titles change without the item list changing.
    Instantiator {
        model: Platform.standalone ? SystemTray.items : null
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

    Connections {
        target: BerserkerctlBackend
        function onEventReceived(service, _data) {
            if (service === "tray.changed" || service === "tray.removed")
                root.loadItems();
        }
    }

    function call(method, params, callback) {
        BerserkerctlBackend.call(method, params || {}, callback);
    }

    function loadItems(callback) {
        if (Platform.standalone) {
            root.loadItemsX11();
            if (callback) callback(root.items, "");
            return;
        }
        call("Tray.List", {}, (entries, error) => {
            if (error) {
                console.warn("BerserkerctlSystemTray: failed to list tray items:", error);
                if (callback) callback([], error);
                return;
            }
            const names = [...new Set((entries || []).map(item => item.iconName).filter(Boolean))];
            call("Icon.ResolveMany", {names: names, size: 48, scale: 1}, (paths, iconError) => {
                if (iconError) console.warn("BerserkerctlSystemTray: failed to resolve tray icons:", iconError);
                root.items = (entries || []).map(item => Object.assign({}, item, {
                    iconPath: BerserkerctlBackend.imageUrl(item.iconPath || (paths || {})[item.iconName] || ""),
                    hasMenu: !!item.menu || item.itemIsMenu
                }));
                root.ready = true;
                if (callback) callback(root.items, "");
            });
        });
    }

    function activate(id, callback) {
        if (Platform.standalone) {
            root.x11Item(id)?.activate();
            if (callback) callback({ok: true}, "");
            return;
        }
        call("Tray.Activate", {id: id}, callback);
    }

    function secondaryActivate(id, callback) {
        if (Platform.standalone) {
            root.x11Item(id)?.secondaryActivate();
            if (callback) callback({ok: true}, "");
            return;
        }
        call("Tray.SecondaryActivate", {id: id}, callback);
    }

    function contextMenu(id, x, y, callback) {
        if (Platform.standalone) {
            // Items without a DBusMenu get the secondary action instead.
            root.x11Item(id)?.secondaryActivate();
            if (callback) callback({ok: true}, "");
            return;
        }
        call("Tray.ContextMenu", {id: id, x: x || 0, y: y || 0}, callback);
    }

    function scroll(id, delta, orientation) {
        if (Platform.standalone) {
            root.x11Item(id)?.scroll(delta, orientation === "horizontal");
            return;
        }
        call("Tray.Scroll", {id: id, delta: delta, orientation: orientation || "vertical"});
    }

    function loadMenu(id, callback) {
        if (Platform.standalone) {
            root.loadMenuX11(id, callback);
            return;
        }
        call("Tray.Menu", {id: id}, (result, error) => {
            if (error) {
                if (callback) callback([], error);
                return;
            }
            const items = result?.items || [];
            const iconNames = [];
            const collect = nodes => {
                for (let i = 0; i < nodes.length; i++) {
                    if (nodes[i].iconName) iconNames.push(nodes[i].iconName);
                    collect(nodes[i].children || []);
                }
            };
            collect(items);
            const names = [...new Set(iconNames)];
            call("Icon.ResolveMany", {names: names, size: 32, scale: 1}, (paths, iconError) => {
                if (iconError) console.warn("BerserkerctlSystemTray: failed to resolve menu icons:", iconError);
                const mapIcons = nodes => nodes.map(item => Object.assign({}, item, {
                    iconPath: BerserkerctlBackend.imageUrl(item.iconData || (paths || {})[item.iconName] || (item.iconName ? "image://icon/" + item.iconName : "")),
                    children: mapIcons(item.children || [])
                }));
                if (callback) callback(mapIcons(items), "");
            });
        });
    }

    function menuEvent(id, menuId, event) {
        if (Platform.standalone) {
            root.x11Entries[id + menuId]?.triggered();
            return;
        }
        call("Tray.MenuEvent", {id: id, menuId: menuId, event: event || "clicked"});
    }

    Component.onCompleted: {
        root.loadItems();
    }
}
