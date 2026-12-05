pragma Singleton

import QtQuick
import Quickshell
import qs.modules.common

Singleton {
    id: root

    readonly property var catalog: [
        { key: "clock",       icon: "schedule",          name: Translation.tr("Clock") },
        { key: "weather",     icon: "partly_cloudy_day", name: Translation.tr("Weather") },
        { key: "calendar",    icon: "calendar_month",    name: Translation.tr("Calendar") },
        { key: "worldClock",  icon: "public",            name: Translation.tr("World Clock") },
        { key: "media",       icon: "music_note",        name: Translation.tr("Media") },
        { key: "visualizer",  icon: "graphic_eq",        name: Translation.tr("Visualizer") },
        { key: "resources",   icon: "monitor_heart",     name: Translation.tr("Resources") },
        { key: "userCard",    icon: "person",            name: Translation.tr("User Card") },
        { key: "todo",        icon: "add_task",          name: Translation.tr("To-Do") },
        { key: "notes",       icon: "note_stack_add",    name: Translation.tr("Notes") },
        { key: "timers",      icon: "timer",             name: Translation.tr("Timers") },
        { key: "images",      icon: "photo_library",     name: Translation.tr("Image Converter") },
        { key: "customImage", icon: "image",             name: Translation.tr("Custom Image") },
        { key: "imageCard",   icon: "photo_size_select_large", name: Translation.tr("Image Card") },
        { key: "sticker",     icon: "sticker",           name: Translation.tr("Sticker") }
    ]

    readonly property var hidden: Array.from(Config.options.background.widgets.menuHidden)
    readonly property var menuItems: catalog.filter(w => !hidden.includes(w.key))
    readonly property int enabledCount: catalog.filter(w => isEnabled(w.key)).length

    // One placement for every widget at once (each still has its own, e.g. the clock's). Not the visualizer:
    // it's pinned to the bottom of the screen.
    readonly property var placementKeys: catalog.map(w => w.key).filter(k => k !== "visualizer").concat(["customText"])
    // the placement they all share, "" when they differ
    readonly property string placementStrategy: {
        const strategies = new Set(placementKeys.map(k => Config.options.background.widgets[k].placementStrategy));
        return strategies.size === 1 ? Array.from(strategies)[0] : "";
    }
    function setPlacementStrategy(value) {
        for (const k of placementKeys)
            Config.options.background.widgets[k].placementStrategy = value;
    }

    // with "Choose widgets per wallpaper" (autoChoose): always on, whichever others are chosen
    readonly property var pinned: Array.from(Config.options.background.widgets.pinned)
    function isPinned(key) {
        return pinned.includes(key);
    }
    function setPinned(key, value) {
        if (isPinned(key) === value)
            return;
        const next = pinned.filter(k => k !== key);
        if (value) {
            next.push(key);
            setEnabled(key, true);
        }
        Config.options.background.widgets.pinned = next;
    }

    function isEnabled(key) {
        return Config.options.background.widgets[key].enable;
    }

    function setEnabled(key, value) {
        Config.options.background.widgets[key].enable = value;
    }

    function isStarred(key) {
        return !hidden.includes(key);
    }

    function setStarred(key, starred) {
        const next = hidden.filter(k => k !== key);
        if (!starred) next.push(key);
        Config.options.background.widgets.menuHidden = next;
    }

    function toggleStar(key) {
        setStarred(key, !isStarred(key));
    }
}
