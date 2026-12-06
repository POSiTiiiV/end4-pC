import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.common.widgets.widgetCanvas
import qs.modules.ii.background.widgets

AbstractBackgroundWidget {
    Component.onCompleted: ResourceUsage.consumers++
    Component.onDestruction: ResourceUsage.consumers--
    id: root
    configEntryName: "resources"
    hoverEnabled: true

    property real cardSpacing: 12
    property real cardHeight: 120
    property real cardWidth: (420 - cardSpacing * 2) / 3
    property bool isVertical: root.configEntry.vertical ?? false
    property bool isExpanded: root.configEntry.expanded ?? false

    // the cards shown: configEntry.cards, plus configEntry.moreCards when expanded (ids in Config.qml); a string so
    // the cards stay put while the readings change
    function available(id) {
        const g = id.match(/^gpu(\d+)/);
        if (g) return parseInt(g[1]) < ResourceUsage.gpus.length;
        return id !== "battery" || Battery.available;
    }
    readonly property string cardSpec: (root.isExpanded ? [...root.configEntry.cards, ...root.configEntry.moreCards] : [...root.configEntry.cards])
        .filter(id => root.available(id)).join(",")
    readonly property var cardIds: cardSpec ? cardSpec.split(",") : []
    readonly property bool canExpand: [...root.configEntry.moreCards].some(id => root.available(id))

    // horizontal: up to 3 per row; vertical: up to 4 per column
    function gridSize(n, vertical) {
        const rows = vertical ? Math.min(Math.max(n, 1), 4) : Math.ceil(Math.max(n, 1) / 3);
        const cols = vertical ? Math.ceil(Math.max(n, 1) / rows) : Math.min(Math.max(n, 1), 3);
        return { rows, cols, w: cols * cardWidth + (cols - 1) * cardSpacing, h: rows * cardHeight + (rows - 1) * cardSpacing };
    }
    lookOptions: [false, true].map(v => {
        const g = root.gridSize(root.cardIds.length, v);
        return { look: { vertical: v, expanded: root.isExpanded }, w: g.w, h: g.h };
    })

    function cardInfo(id) {
        const gm = id.match(/^gpu(\d+)(temp|vram)?$/);
        if (gm) {
            const g = ResourceUsage.gpus[parseInt(gm[1])];
            if (!g) return { icon: "developer_board", value: "--", label: "GPU" };
            if (gm[2] === "temp") return { icon: "thermostat", value: Math.round(g.temp) + "°C", label: g.name };
            const gb = kb => { const v = kb / 1048576; return (v < 10 ? v.toFixed(1) : v.toFixed(0)) + "G"; };
            if (gm[2] === "vram") return { icon: "memory_alt", value: gb(g.vramUsed), label: `${g.short} VRAM of ${gb(g.vramTotal)}` };
            return { icon: g.icon, value: Math.round(g.usage * 100) + "%", label: g.name };
        }
        switch (id) {
        case "cpu": return { icon: "planner_review", value: Math.round(ResourceUsage.cpuUsage * 100) + "%", label: "CPU" };
        case "cputemp": return { icon: "thermostat", value: Math.round(ResourceUsage.cpuTemp) + "°C", label: "CPU" };
        case "ram": return { icon: "memory", value: Math.round(ResourceUsage.memoryUsedPercentage * 100) + "%", label: "RAM" };
        case "swap": return { icon: "swap_horiz", value: Math.round(ResourceUsage.swapUsedPercentage * 100) + "%", label: "Swap" };
        case "disk": return { icon: "storage", value: Math.round(ResourceUsage.diskUsedPercentage * 100) + "%", label: "Disk" };
        case "net": {
            const rate = b => b >= 1048576 ? (b / 1048576).toFixed(1) + "M" : Math.round(b / 1024) + "K";
            return { icon: "network_check", value: "↓" + rate(ResourceUsage.netDown), label: `Network/s · ↑ ${rate(ResourceUsage.netUp)}` };
        }
        case "battery": return { icon: "battery_full", value: Math.round(Battery.percentage * 100) + "%", label: "Battery" };
        }
        return { icon: "help", value: "--", label: id };
    }
    readonly property var tones: [
        { shape: MaterialShape.Shape.Gem, bg: Appearance.colors.colPrimaryContainer, fg: Appearance.colors.colPrimary },
        { shape: MaterialShape.Shape.Cookie4Sided, bg: Appearance.colors.colSecondaryContainer, fg: Appearance.colors.colSecondary },
        { shape: MaterialShape.Shape.Cookie12Sided, bg: Appearance.colors.colTertiaryContainer, fg: Appearance.colors.colTertiary }
    ]

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    component StatCard: WidgetCard {
        id: statCard
        property string icon: ""
        property string value: ""
        property string label: ""
        property int shape: MaterialShape.Shape.Cookie12Sided
        property color bgColor: Appearance.colors.colPrimaryContainer
        property color shapeColor: Appearance.colors.colPrimary

        implicitWidth: root.cardWidth
        implicitHeight: root.cardHeight
        widget: root
        color: statCard.bgColor

        ColumnLayout {
            anchors {
                fill: parent
                margins: 14
            }
            spacing: -4

            MaterialShapeWrappedMaterialSymbol {
                Layout.alignment: Qt.AlignRight
                shape: statCard.shape
                color: statCard.shapeColor
                colSymbol: Appearance.colors.colOnPrimary
                text: statCard.icon
                iconSize: 18
                fill: 1
                padding: 6
                implicitWidth: 34
                implicitHeight: 34
            }

            Item { Layout.fillHeight: true }

            StyledText {
                text: statCard.value
                font.pixelSize: Appearance.font.pixelSize.hugeass
                font.weight: Font.Bold
                color: Appearance.colors.colOnPrimaryContainer
            }

            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: statCard.label
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnPrimaryContainer
                opacity: 0.6
            }
        }
    }

    Grid {
        id: row
        readonly property var size: root.gridSize(root.cardIds.length, root.isVertical)
        flow: root.isVertical ? Grid.TopToBottom : Grid.LeftToRight
        columns: size.cols
        rows: size.rows
        spacing: root.cardSpacing

        Repeater {
            model: root.cardIds
            StatCard {
                required property string modelData
                required property int index
                readonly property var info: root.cardInfo(modelData)
                readonly property var tone: root.tones[index % 3]
                icon: info.icon
                value: info.value
                label: info.label
                shape: tone.shape
                bgColor: tone.bg
                shapeColor: tone.fg
            }
        }
    }
    WidgetFlipHandle {
        anchorItem: root
        corner: "topRight"
        icon: "expand_more"
        quarterTurns: root.isExpanded ? 2 : 0
        hoverActive: root.containsMouse
        locked: Config.options.background.widgetsLocked || (!root.canExpand && !root.isExpanded)
        onClicked: {
            root.configEntry.expanded = !root.isExpanded   // via the config, like vertical (per-wallpaper restore)
            quarterTurns = Qt.binding(() => root.isExpanded ? 2 : 0)
        }
    }
    WidgetFlipHandle {
        anchorItem: root
        hoverActive: root.containsMouse
        locked: Config.options.background.widgetsLocked
        onClicked: {
            // via the config only: setting isVertical here would cut it off from the config (per-wallpaper restore)
            root.configEntry.vertical = !root.isVertical
        }
    }
}
