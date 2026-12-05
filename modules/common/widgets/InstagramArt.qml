import QtQuick
import Quickshell
import Quickshell.Wayland

// Instagram reels carry no artwork (the browser offers its own logo or a 32 px site icon), so for the
// Instagram panel's player this shows the panel itself: a frame of its window every 2 s, cropped to
// fill like the cover art; the sharp app icon until a frame arrives or without a panel window.
// Put it over the cover art and give it the player.
Item {
    id: root
    required property var player
    readonly property bool applies: (player?.trackTitle ?? "").includes("Instagram")   // the page's title
    readonly property var window: applies
        ? ToplevelManager.toplevels.values.find(t => t.appId === "chrome-www.instagram.com__-Default") ?? null
        : null

    visible: applies
    clip: true

    Rectangle {
        anchors.fill: parent
        color: "#000000"
    }

    Image {
        anchors.centerIn: parent
        width: Math.min(parent.width, parent.height) * 0.55
        height: width
        source: Quickshell.iconPath("instagram")
        sourceSize: Qt.size(width * 2, height * 2)
        visible: !frame.hasContent
    }

    ScreencopyView {
        id: frame
        anchors.centerIn: parent
        captureSource: root.window
        live: false
        readonly property real cover: sourceSize.width > 0 && sourceSize.height > 0
            ? Math.max(root.width / sourceSize.width, root.height / sourceSize.height) : 1
        width: sourceSize.width * cover
        height: sourceSize.height * cover
        visible: hasContent
    }

    Timer {
        running: root.window !== null
        interval: 2000
        repeat: true
        triggeredOnStart: true
        onTriggered: frame.captureFrame()
    }
}
