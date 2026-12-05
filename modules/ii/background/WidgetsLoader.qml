pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.widgetCanvas

import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.clock
import qs.modules.ii.background.widgets.weather
import qs.modules.ii.background.widgets.media
import qs.modules.ii.background.widgets.images
import qs.modules.ii.background.widgets.resources
import qs.modules.ii.background.widgets.visualizer
import qs.modules.ii.background.widgets.calendar
import qs.modules.ii.background.widgets.worldclock
import qs.modules.ii.background.widgets.usercard
import qs.modules.ii.background.widgets.notes
import qs.modules.ii.background.widgets.todo
import qs.modules.ii.background.widgets.timers
import qs.modules.ii.background.widgets.customtext

Item {
    id: root

    required property var screen
    required property var wallpaperItem
    required property bool wallpaperSafetyTriggered

    readonly property bool onThisScreen: Config.options.background.screenList.length === 0
        || Config.options.background.screenList.includes(root.screen.name)

    // Widgets without a saved spot are placed together as one aligned group (a column, two columns or a row,
    // like the community presets) on a least/most busy stretch still free, the clock on its own; a random one
    // of the good arrangements (least_busy_region.py --layout). Then their spots are saved, so they stay put.
    // Nothing else moves them: dragging one or resizing it leaves the others where they are. Widgets without a
    // saved look on this wallpaper (new wallpaper, Rearrange, just switched on) also get a size/orientation that
    // fits there (lookOptions), saved too.
    function requestLayout() {
        layoutTimer.restart();
    }
    Timer {
        id: layoutTimer
        interval: 300
        onTriggered: root._layout()
    }
    // which widgets are on, saved per wallpaper whenever you switch one on or off
    property bool _restoring: false
    function saveEnabled() {
        if (root._restoring || !Config.ready)
            return;
        const on = {};
        for (const m of widgetRepeater.model)
            on[m.key] = !!Config.options.background.widgets[m.key].enable;
        WidgetPositions.setEnabled(WidgetPositions.currentWallpaper, on);
    }
    function saveLook(widget) {
        if (widget.lookKeys.length)
            WidgetPositions.setLook(WidgetPositions.currentWallpaper, widget.configEntryName, widget.look);
    }
    function savePosition(widget) {
        delete root._placedOn[widget.configEntryName];
        WidgetPositions.set(WidgetPositions.currentWallpaper, root.screen.name, widget.configEntryName, [widget.x, widget.y]);
    }
    // widget -> the picture its spot was auto-placed on since this wallpaper was set. The background can still
    // show the previous picture for a moment (fitted copy, video thumbnail): such a spot is placed again.
    property var _placedOn: ({})
    // widgets that had no saved look on this wallpaper: placing them picks their look too
    property var _freshLook: ({})
    // widgets switched on by autoChoice() and not placed yet: the placer may leave them out (switch them off)
    property var _optional: ({})
    // "Choose widgets per wallpaper" on a wallpaper without a widget choice (new, or Rearrange): the pinned
    // widgets plus 3-5 in all (like most presets) of the others you have used, i.e. switched on on some
    // wallpaper, so it never brings up a widget you never wanted. The visualizer is left as it is.
    function autoChoice() {
        const used = new Set();
        for (const wallpaper in WidgetPositions.positions) {
            const on = WidgetPositions.positions[wallpaper]._enabled ?? {};
            for (const k in on)
                if (on[k])
                    used.add(k);
        }
        const keys = DesktopWidgets.placementKeys;
        const pool = keys.filter(k => (used.has(k) || DesktopWidgets.isEnabled(k)) && !DesktopWidgets.isPinned(k));
        for (let i = pool.length - 1; i > 0; i--) {
            const j = Math.floor(Math.random() * (i + 1));
            [pool[i], pool[j]] = [pool[j], pool[i]];
        }
        const picked = pool.slice(0, Math.max(0, 3 + Math.floor(Math.random() * 3) - DesktopWidgets.pinned.length));
        root._optional = {};
        const on = {};
        for (const k of keys) {
            on[k] = DesktopWidgets.isPinned(k) || picked.includes(k);
            if (picked.includes(k))
                root._optional[k] = true;
        }
        return on;
    }
    Connections {
        target: WidgetPositions
        function onPositionsChanged() { root.requestLayout(); }   // e.g. reset
        function onReadyChanged() { root.requestLayout(); }
        function onCurrentWallpaperChanged() {
            root._placedOn = {};
            root._freshLook = {};
            root._optional = {};
            root.requestLayout();
        }
    }
    // screen edges the bar (and any other panel with an exclusive zone) takes: the layout keeps its margin from
    // them, not from the screen edge. Hyprland's figure, else the bar's size (as MediaControls does)
    function _reserved() {
        const r = HyprlandData.monitors.find(m => m.name === root.screen.name)?.reserved;
        if (r)
            return { left: r[0], top: r[1], right: r[2], bottom: r[3] };
        const bar = Config.options.bar;
        return bar.vertical ? { [bar.bottom ? "right" : "left"]: Appearance.sizes.verticalBarWidth }
            : { [bar.bottom ? "bottom" : "top"]: Appearance.sizes.barHeight };
    }
    function _layout() {
        // before both have loaded, the defaults would be saved as this wallpaper's choice
        if (!Config.ready || !WidgetPositions.ready)
            return;
        const wallpaper = WidgetPositions.currentWallpaper;
        const all = [];
        for (let i = 0; i < widgetRepeater.count; i++) {
            const w = widgetRepeater.itemAt(i)?.item;
            if (w && "placer" in w)
                all.push(w);
        }
        // widgets you had switched on for this wallpaper; the first time it's shown, the current choice (or with
        // "Choose widgets per wallpaper", autoChoice()) is saved for it, so coming back after changing them
        // on another wallpaper restores it. Pinned widgets are on whatever was saved, while that setting is on.
        const auto = Config.options.background.widgets.autoChoose;
        const saved = WidgetPositions.getEnabled(wallpaper);
        const on = saved ?? (auto ? root.autoChoice() : null);
        let toggled = false;
        root._restoring = true;
        for (const key of Object.keys(on ?? {}).concat(auto && on ? DesktopWidgets.pinned : [])) {
            const entry = Config.options.background.widgets[key];
            const value = !!on[key] || (auto && DesktopWidgets.isPinned(key));
            if (entry && entry.enable !== value) {
                entry.enable = value;
                toggled = true;
            }
        }
        root._restoring = false;
        if (!saved)
            root.saveEnabled();
        if (toggled) {
            root.requestLayout();
            return;
        }
        // sizes/orientations you picked on this wallpaper (the current look is saved for it where it has none);
        // lay out again once the widgets have resized
        let restyled = false;
        for (const w of all) {
            const saved = WidgetPositions.getLook(wallpaper, w.configEntryName);
            if (!saved)
                root._freshLook[w.configEntryName] = true;
            const look = saved ?? {};
            for (const k of w.lookKeys) {
                if (look[k] !== undefined && w.configEntry[k] !== look[k]) {
                    w.configEntry[k] = look[k];
                    restyled = true;
                }
            }
            root.saveLook(w);
        }
        if (restyled) {
            root.requestLayout();
            return;
        }
        // saved spots, kept within the screen
        const placed = all.filter(w => w.placementStrategy !== "free");
        for (const w of placed) {
            const xy = WidgetPositions.get(wallpaper, root.screen.name, w.configEntryName);
            const stale = root._placedOn[w.configEntryName] !== undefined && root._placedOn[w.configEntryName] !== w.wallpaperPath;
            w.movedByHand = !!xy && !stale;
            if (w.movedByHand) {
                w.targetX = Math.max(0, Math.min(xy[0], w.scaledScreenWidth - w.width));
                w.targetY = Math.max(0, Math.min(xy[1], w.scaledScreenHeight - w.height));
            }
        }
        const path = placed[0]?.wallpaperPath ?? "";
        if (!placed.length || !path)
            return;
        // widgets with a spot go along too (x, y), to get the wallpaper's colour under them
        const box = w => [Math.round(w.x), Math.round(w.y), Math.round(w.width), Math.round(w.height)];
        // shortcut: with widgets on several screens, each screen picks looks on its own (the look is per
        // wallpaper, shared); pick them on one screen only if that setup is ever used.
        const options = placed.map(w => !w.movedByHand && root._freshLook[w.configEntryName] ? w.lookOptions : []);
        layoutProc.targets = placed;
        layoutProc.options = options;
        layoutProc.wallpaper = wallpaper;
        layoutProc.image = path;
        layoutProc.command = [Quickshell.shellPath("scripts/images/least-busy-region-venv.sh"), "--layout", path,
            String(Math.round(root.screen.width)), String(Math.round(root.screen.height)),
            JSON.stringify({
                widgets: placed.map((w, i) => Object.assign({ w: Math.round(w.width) || 300, h: Math.round(w.height) || 300, busiest: w.placementStrategy === "mostBusy",
                        alone: w.configEntryName === "clock", optional: !w.movedByHand && !!root._optional[w.configEntryName] },
                    w.movedByHand ? { x: Math.round(w.targetX), y: Math.round(w.targetY) } : {},
                    options[i].length ? { sizes: options[i].map(o => [Math.round(o.w), Math.round(o.h)]) } : {})),
                avoid: all.filter(w => !placed.includes(w)).map(box),
                reserved: root._reserved()
            })];
        layoutProc.running = false;
        layoutProc.running = true;
    }
    Process {
        id: layoutProc
        property var targets: []
        property var options: []
        property string wallpaper: ""
        property string image: ""
        stdout: StdioCollector {
            onStreamFinished: {
                let res = [];
                try {
                    res = JSON.parse(text);
                } catch (e) {
                    return;
                }
                if (layoutProc.wallpaper !== WidgetPositions.currentWallpaper)
                    return;   // the wallpaper changed meanwhile: a new layout is on its way
                layoutProc.targets.forEach((w, i) => {
                    const r = res[i];
                    if (!r || !w || w.placementStrategy === "free")
                        return;
                    delete root._optional[w.configEntryName];
                    if (r.drop) {
                        w.configEntry.enable = false;   // doesn't fit this wallpaper; saved as its choice
                        return;
                    }
                    w.dominantColor = r.dominant_color;
                    if (w.movedByHand)
                        return;
                    // the picked look; the widget takes that size once it has re-rendered
                    const option = layoutProc.options[i]?.[r.look];
                    for (const k in option?.look ?? {})
                        w.configEntry[k] = option.look[k];
                    w.targetX = r.center_x * w.wallpaperScale - (option?.w ?? w.width) / 2;
                    w.targetY = r.center_y * w.wallpaperScale - (option?.h ?? w.height) / 2;
                    WidgetPositions.set(layoutProc.wallpaper, root.screen.name, w.configEntryName, [w.targetX, w.targetY]);
                    root._placedOn[w.configEntryName] = layoutProc.image;
                });
            }
        }
    }

    Repeater {
        id: widgetRepeater
        model: [
            { key: "visualizer" },
            { key: "customImage" },
            { key: "imageCard" },
            { key: "sticker" },
            { key: "calendar" },
            { key: "weather" },
            { key: "clock", alwaysOnLock: true },
            { key: "notes" },
            { key: "media" },
            { key: "images" },
            { key: "resources" },
            { key: "worldClock" },
            { key: "userCard" },
            { key: "todo" },
            { key: "timers" },
            { key: "customText" },
        ]

        delegate: FadeLoader {
            id: loaderDelegate
            required property var modelData

            property bool enableLoading: true
            readonly property bool widgetEnabled: Config.options.background.widgets[loaderDelegate.modelData.key].enable
            onWidgetEnabledChanged: root.saveEnabled()

            shown: Config.options.background.widgets[loaderDelegate.modelData.key].enable
                && loaderDelegate.enableLoading
                && (loaderDelegate.modelData.alwaysOnLock
                    ? (GlobalStates.screenLocked || root.onThisScreen)
                    : root.onThisScreen)

            sourceComponent: {
                switch (loaderDelegate.modelData.key) {
                    case "visualizer":  return visualizerComp
                    case "customImage": return customImageComp
                    case "imageCard":   return imageCardComp
                    case "sticker":     return stickerComp
                    case "calendar":    return calendarComp
                    case "weather":     return weatherComp
                    case "clock":       return clockComp
                    case "notes":       return notesComp
                    case "media":       return mediaComp
                    case "images":      return imagesComp
                    case "resources":   return resourcesComp
                    case "worldClock":  return worldClockComp
                    case "userCard":    return userCardComp
                    case "todo":        return todoComp
                    case "timers":      return timersComp
                    case "customText":  return customTextComp
                }
                return null
            }

            onItemChanged: {
                if (loaderDelegate.item && "placer" in loaderDelegate.item)
                    loaderDelegate.item.placer = root;
                root.requestLayout();
            }

            onLoaded: {
                if (loaderDelegate.modelData.key === "media" && loaderDelegate.item && loaderDelegate.item.requestReset) {
                    loaderDelegate.item.requestReset.connect(() => {
                        loaderDelegate.enableLoading = false
                        mediaResetTimer.restart()
                    })
                }
            }

            Timer {
                id: mediaResetTimer
                interval: 500
                onTriggered: loaderDelegate.enableLoading = true
            }
        }
    }

    Component {
        id: visualizerComp
        VisualizerWidget {
            showSelectionBorder: false
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            pinnedBottom: true
        }
    }
    Component {
        id: imageCardComp
        ImageCardWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: customImageComp
        CustomImage {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: stickerComp
        StickerWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: calendarComp
        CalendarWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: weatherComp
        WeatherWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: clockComp
        ClockWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperSafetyTriggered: root.wallpaperSafetyTriggered
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: notesComp
        NotesWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: mediaComp
        MediaWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: imagesComp
        ImageConverterWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: resourcesComp
        ResourcesWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: worldClockComp
        WorldClockWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: userCardComp
        UserCardWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: todoComp
        TodoWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: timersComp
        TimerWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
    Component {
        id: customTextComp
        CustomTextWidget {
            screenWidth: root.screen.width
            screenHeight: root.screen.height
            scaledScreenWidth: root.screen.width
            scaledScreenHeight: root.screen.height
            wallpaperScale: 1
            wallpaperItem: root.wallpaperItem
        }
    }
}