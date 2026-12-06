pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Qt5Compat.GraphicalEffects
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.overlay

StyledOverlayWidget {
    Component.onCompleted: ResourceUsage.consumers++
    Component.onDestruction: ResourceUsage.consumers--
    id: root
    minimumWidth: 340
    minimumHeight: 200
    function pct(history) { return history.length ? (history[history.length - 1] * 100).toFixed(1) + "%" : "--"; }
    function rate(b) { return b >= 1048576 ? (b / 1048576).toFixed(1) + " MB/s" : Math.round(b / 1024) + " KB/s"; }
    function gb(kb) { return (kb / 1048576).toFixed(1); }
    // Each tab: icon, name, history (0-1, what the graph draws), value (big text), detail (line under it)
    property list<var> resources: [
        {
            "icon": "planner_review",
            "name": Translation.tr("CPU"),
            "history": ResourceUsage.cpuUsageHistory,
            "value": pct(ResourceUsage.cpuUsageHistory),
            "detail": Translation.tr("of %1").arg(ResourceUsage.maxAvailableCpuString)
                + (ResourceUsage.cpuTemp > 0 ? ` · ${Math.round(ResourceUsage.cpuTemp)} °C` : "")
        },
        {
            "icon": "memory",
            "name": Translation.tr("RAM"),
            "history": ResourceUsage.memoryUsageHistory,
            "value": pct(ResourceUsage.memoryUsageHistory),
            "detail": Translation.tr("of %1").arg(ResourceUsage.maxAvailableMemoryString)
        },
        {
            "icon": "swap_horiz",
            "name": Translation.tr("Swap"),
            "history": ResourceUsage.swapUsageHistory,
            "value": pct(ResourceUsage.swapUsageHistory),
            "detail": Translation.tr("of %1").arg(ResourceUsage.maxAvailableSwapString)
        },
        ...ResourceUsage.gpus.map(g => {
            const h = ResourceUsage.gpuUsageHistories[g.key] ?? [];
            return {
                "icon": g.icon,
                "name": g.short,
                "history": h,
                "value": pct(h),
                "detail": `${g.name} · ${Math.round(g.temp)} °C` + (g.vramTotal > 0 ? ` · VRAM ${gb(g.vramUsed)} / ${gb(g.vramTotal)} GB` : "")
            };
        }),
        {
            "icon": "network_check",
            "name": Translation.tr("Net"),
            // scaled to the busiest moment on screen
            "history": ResourceUsage.netDownHistory.map(v => v / Math.max(1, ...ResourceUsage.netDownHistory)),
            "value": "↓ " + rate(ResourceUsage.netDown),
            "detail": "↑ " + rate(ResourceUsage.netUp)
        },
    ]

    contentItem: OverlayBackground {
        id: contentItem
        radius: root.contentRadius
        property real padding: 4
        ColumnLayout {
            id: contentColumn
            anchors {
                fill: parent
                margins: parent.padding
            }
            spacing: 8

            SecondaryTabBar {
                id: tabBar

                currentIndex: Persistent.states.overlay.resources.tabIndex
                onCurrentIndexChanged: {
                    Persistent.states.overlay.resources.tabIndex = tabBar.currentIndex;
                }

                Repeater {
                    model: root.resources.length
                    delegate: SecondaryTabButton {
                        required property int index
                        property var modelData: root.resources[index]
                        buttonIcon: modelData.icon
                        buttonText: tabBar.width / root.resources.length >= 80 ? modelData.name : ""   // icons only when narrow
                    }
                }
            }

            ResourceSummary {
                Layout.margins: 8
                history: root.resources[tabBar.currentIndex]?.history ?? []
                value: root.resources[tabBar.currentIndex]?.value ?? "--"
                detail: root.resources[tabBar.currentIndex]?.detail ?? ""
            }
        }
    }

    component ResourceSummary: RowLayout {
        id: resourceSummary
        required property list<real> history
        required property string value
        required property string detail
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 12

        ColumnLayout {
            spacing: 2
            StyledText {
                text: resourceSummary.value
                font {
                    family: Appearance.font.family.numbers
                    variableAxes: Appearance.font.variableAxes.numbers
                    pixelSize: Appearance.font.pixelSize.huge
                }
            }
            StyledText {
                Layout.maximumWidth: 140
                wrapMode: Text.Wrap
                text: resourceSummary.detail
                font {
                    // family: Appearance.font.family.numbers
                    // variableAxes: Appearance.font.variableAxes.numbers
                    pixelSize: Appearance.font.pixelSize.smallie
                }
                color: Appearance.colors.colSubtext
            }
            Item {
                Layout.fillHeight: true
            }
        }
        Rectangle {
            id: graphBg
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Appearance.rounding.small
            color: Appearance.colors.colSecondaryContainer
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: graphBg.width
                    height: graphBg.height
                    radius: graphBg.radius
                }
            }
            Graph {
                anchors.fill: parent
                values: resourceSummary.history
                points: ResourceUsage.historyLength
                alignment: Graph.Alignment.Right
            }
        }
    }
}
