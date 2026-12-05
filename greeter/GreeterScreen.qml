import QtQuick
import Qt5Compat.GraphicalEffects
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.panels.lock
import qs.modules.ii.lock
import qs.modules.ii.background.widgets.clock

// One screen of the greeter: what the lock screen shows (Background.qml's locked
// wallpaper blur + clock widget, then LockSurface), from the same config keys.
Item {
    id: screenRoot
    required property LockContext context
    readonly property var bg: Config.options.background
    readonly property var blurCfg: Config.options.lock.blur

    Rectangle { // shows when the wallpaper can't be read
        anchors.fill: parent
        color: Appearance.colors.colLayer0
    }

    Image {
        id: wallpaper
        anchors.fill: parent
        visible: !screenRoot.blurCfg.enable
        source: {
            if (screenRoot.bg.lockWall) return screenRoot.bg.lockWall;
            const p = screenRoot.bg.wallpaperPath;
            return /\.(mp4|webm|mkv|avi|mov|gif)$/i.test(p) ? screenRoot.bg.thumbnailPath : p;
        }
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }

    GaussianBlur {
        anchors.fill: parent
        visible: screenRoot.blurCfg.enable
        source: wallpaper
        scale: screenRoot.blurCfg.extraZoom
        radius: screenRoot.blurCfg.radius
        samples: screenRoot.blurCfg.size
        Rectangle {
            anchors.fill: parent
            color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.7)
        }
    }

    ClockWidget {
        screenWidth: screenRoot.width
        screenHeight: screenRoot.height
        scaledScreenWidth: screenRoot.width
        scaledScreenHeight: screenRoot.height
        wallpaperScale: 1
        wallpaperItem: wallpaper
    }

    LockSurface {
        anchors.fill: parent
        context: screenRoot.context
        active: true
    }
}
