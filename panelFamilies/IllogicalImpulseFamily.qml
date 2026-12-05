import QtQuick
import Quickshell

import qs
import qs.modules.common
import qs.modules.ii.background
import qs.modules.ii.bar
import qs.modules.ii.cheatsheet
import qs.modules.ii.dock
import qs.modules.ii.equalizer
import qs.modules.ii.lock
import qs.modules.ii.mediaControls
import qs.modules.ii.notificationPopup
import qs.modules.ii.onScreenDisplay
import qs.modules.ii.onScreenKeyboard
import qs.modules.ii.overview
import qs.modules.ii.polkit
import qs.modules.ii.settings
import qs.modules.ii.regionSelector
import qs.modules.ii.screenCorners
import qs.modules.ii.screenTranslator
import qs.modules.ii.sessionScreen
import qs.modules.ii.sidebarLeft
import qs.modules.ii.sidebarRight
import qs.modules.ii.overlay
import qs.modules.ii.verticalBar
import qs.modules.ii.wallpaperSelector
import qs.modules.ii.desktopMenu
import qs.modules.ii.dropover
import qs.modules.ii.frame

Scope {
    id: root

    // What you see at login (bar, wallpaper, corners, frame, dock) plus lock and notifications
    // load first; the rest only appears when opened, so it loads after the first frames.
    property bool restReady: false
    Timer {
        running: Config.ready
        interval: 500
        onTriggered: root.restReady = true
    }

    PanelLoader { extraCondition: !Config.options.bar.vertical; component: Bar {} }
    PanelLoader { component: Background {} }
    PanelLoader { extraCondition: root.restReady; component: Cheatsheet {} }
    PanelLoader { extraCondition: Config.options.dock.enable; component: Dock {} }
    PanelLoader { extraCondition: root.restReady; component: EqualizerPopup {} }
    PanelLoader { component: Lock {} }
    PanelLoader { extraCondition: root.restReady; component: MediaControls {} }
    PanelLoader { component: NotificationPopup {} }
    PanelLoader { extraCondition: root.restReady; component: OnScreenDisplay {} }
    PanelLoader { extraCondition: root.restReady; component: OnScreenKeyboard {} }
    PanelLoader { extraCondition: root.restReady; component: Overlay {} }
    PanelLoader { extraCondition: root.restReady; component: Overview {} }
    PanelLoader { extraCondition: root.restReady; component: Polkit {} }
    PanelLoader { extraCondition: root.restReady; component: RegionSelector {} }
    PanelLoader { component: ScreenCorners {} }
    PanelLoader { extraCondition: root.restReady; component: ScreenTranslator {} }
    PanelLoader { extraCondition: root.restReady; component: SessionScreen {} }
    PanelLoader { extraCondition: root.restReady; component: SidebarLeft {} }
    PanelLoader { extraCondition: root.restReady; component: SidebarRight {} }
    PanelLoader { extraCondition: Config.options.bar.vertical; component: VerticalBar {} }
    PanelLoader { extraCondition: root.restReady; component: WallpaperSelector {} }
    PanelLoader { extraCondition: root.restReady; component: Settings {} }
    PanelLoader { extraCondition: root.restReady; component: DesktopMenu {} }
    PanelLoader { extraCondition: GlobalStates.dropShelfOpen; component: DropShelfPanel {} }
    PanelLoader { extraCondition: root.restReady; component: NiriBackdrop {} }
    PanelLoader { component: ScreenFrame {} }
}
