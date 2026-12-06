import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import Quickshell.Io

StyledPopup {
    id: root

    // a string so the cards stay put while the readings change
    readonly property string gpuKeys: ResourceUsage.gpus.map(g => g.key).filter(k => !Config.options.bar.resources.hiddenGpus.includes(k)).join(",")

    function formatKB(kb) {
        return (kb / (1024 * 1024)).toFixed(1) + " GB"
    }

    Row {
        spacing: 5

        Column {
            spacing: 5

            ResourceCard {
                label: "RAM"
                iconText: "memory"
                iconShape: MaterialShape.Shape.Clover4Leaf
                value: ResourceUsage.memoryUsed / ResourceUsage.memoryTotal
                sublabel: root.formatKB(ResourceUsage.memoryUsed) + " / " + root.formatKB(ResourceUsage.memoryTotal)
            }

            ResourceCard {
                label: "CPU"
                iconText: "planner_review"
                iconShape: MaterialShape.Shape.Gem
                value: ResourceUsage.cpuUsage
                sublabel: `${Math.round(ResourceUsage.cpuTemp)}°C`
                sublabelColor: ResourceUsage.cpuTemp > 80 ? Appearance.colors.colError
                    : ResourceUsage.cpuTemp > 60 ? Appearance.m3colors.m3tertiary
                    : Appearance.colors.colOnLayer1
            }
        }

        Column {
            spacing: 5

            ResourceCard {
                label: "Swap"
                iconText: "swap_horiz"
                iconShape: MaterialShape.Shape.Bun
                value: ResourceUsage.swapUsedPercentage
                sublabel: root.formatKB(ResourceUsage.swapUsed) + " / " + root.formatKB(ResourceUsage.swapTotal)
            }

            ResourceCard {
                label: "Disk"
                iconText: "hard_drive"
                iconShape: MaterialShape.Shape.Circle
                value: ResourceUsage.diskUsedPercentage
                sublabel: root.formatKB(ResourceUsage.diskUsed) + " / " + root.formatKB(ResourceUsage.diskTotal)
            }
        }

        Column {
            spacing: 5
            visible: gpuRepeater.count > 0

            Repeater {
                id: gpuRepeater
                model: root.gpuKeys ? root.gpuKeys.split(",") : []
                ResourceCard {
                    required property string modelData
                    readonly property var gpu: ResourceUsage.gpus.find(g => g.key === modelData) ?? null
                    label: gpu?.name ?? "GPU"
                    iconText: gpu?.icon ?? "developer_board"
                    iconShape: MaterialShape.Shape.Cookie7Sided
                    value: gpu?.usage ?? 0
                    sublabel: `${Math.round(gpu?.temp ?? 0)}°C · ${root.formatKB(gpu?.vramUsed ?? 0)} / ${root.formatKB(gpu?.vramTotal ?? 0)}`
                    sublabelColor: (gpu?.temp ?? 0) > 85 ? Appearance.colors.colError
                        : (gpu?.temp ?? 0) > 70 ? Appearance.m3colors.m3tertiary
                        : Appearance.colors.colOnLayer1
                }
            }
        }
    }
}