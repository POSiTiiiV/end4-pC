pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.overlay

// Read-only Hollow Knight: Silksong fishing tracker. Data: scripts/silksong/silksong_fish.py (decrypts the save, never writes to it).
StyledOverlayWidget {
    id: root
    title: "Silksong Fish"
    minimumWidth: 360
    minimumHeight: 420

    property var tracker: null // last JSON from the script; kept while the process is stopped
    property string error: ""
    property string query: ""
    readonly property var fish: tracker?.fish ?? []

    function handle(line) {
        try {
            const o = JSON.parse(line);
            if (o.error) { root.error = o.error; return; }
            root.error = "";
            root.tracker = o;
        } catch (e) {}
    }
    function matches(f) {
        const hay = [f.name, f.primaryArea, f.lure, f.tier, f.hint, f.primaryPlace, ...f.places].join(" ").toLowerCase();
        return root.query.toLowerCase().split(/\s+/).every(w => hay.includes(w));
    }
    function lureName(l) { return l === "Regular" ? Translation.tr("Basic") : l; }
    function byCatchable(a, b) { return (b.catchableNow - a.catchableNow) || (a.num - b.num); }

    readonly property var missingModel: fish.filter(f => f.status === "missing" && matches(f)).sort(byCatchable)
    readonly property var collectedModel: fish.filter(f => f.status !== "missing" && matches(f))
        .sort((a, b) => ((b.status === "carried") - (a.status === "carried")) || (a.num - b.num))
    readonly property var areasModel: {
        const by = new Map();
        for (const f of fish) {
            let a = by.get(f.primaryArea);
            if (!a) { a = { name: f.primaryArea, place: f.primaryPlace, total: 0, caught: 0, hit: false, missing: [] }; by.set(f.primaryArea, a); }
            a.total++;
            const m = matches(f);
            a.hit = a.hit || m;
            if (f.status !== "missing") a.caught++;
            else if (m) a.missing.push(f);
        }
        const done = a => a.caught === a.total;
        return [...by.values()].filter(a => a.hit).map(a => Object.assign(a, { missing: a.missing.sort(byCatchable) }))
            .sort((a, b) => (done(a) - done(b)) || ((b.total - b.caught) - (a.total - a.caught)) || a.name.localeCompare(b.name));
    }

    // Only runs while the overlay is open or the widget is pinned
    Process {
        running: root.visible
        command: ["python3", Quickshell.shellPath("scripts/silksong/silksong_fish.py"), "--watch"]
        stdout: SplitParser { onRead: line => root.handle(line) }
    }
    Process {
        id: refresher
        command: ["python3", Quickshell.shellPath("scripts/silksong/silksong_fish.py"), "--once"]
        stdout: SplitParser { onRead: line => root.handle(line) }
    }

    contentItem: OverlayBackground {
        radius: root.contentRadius
        property real padding: 8

        ColumnLayout {
            anchors {
                fill: parent
                margins: parent.padding
            }
            spacing: 8

            // Header
            RowLayout {
                spacing: 8
                StyledText {
                    text: root.tracker ? root.tracker.collectedCount : "–"
                    font {
                        family: Appearance.font.family.numbers
                        variableAxes: Appearance.font.variableAxes.numbers
                        pixelSize: Appearance.font.pixelSize.huge
                    }
                }
                StyledText {
                    Layout.alignment: Qt.AlignBottom
                    text: "/ 60"
                    color: Appearance.colors.colSubtext
                }
                Badge {
                    visible: (root.tracker?.carriedCount ?? 0) > 0
                    icon: "backpack"
                    label: Translation.tr("+%1 in pocket").arg(root.tracker?.carriedCount ?? 0)
                }
                Item { Layout.fillWidth: true }
                IconToolbarButton {
                    Layout.fillHeight: false
                    implicitHeight: 32
                    text: "refresh"
                    onClicked: if (!refresher.running) refresher.running = true
                    StyledToolTip { text: Translation.tr("Re-read the save") }
                }
            }
            StyledProgressBar {
                Layout.fillWidth: true
                value: root.tracker ? root.tracker.collectedCount / root.tracker.total : 0
            }
            RowLayout {
                spacing: 6
                Badge { icon: "phishing"; label: Translation.tr("Basic"); locked: !root.tracker?.hasLinecaster }
                Badge { icon: "local_fire_department"; label: "Lava"; locked: !root.tracker?.hasLavaLure }
                Badge { icon: "water_drop"; label: "Lifeblood"; locked: !root.tracker?.hasLifebloodLure }
            }
            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colSubtext
                text: root.error ? root.error
                    : !root.tracker ? Translation.tr("Reading save…")
                    : root.tracker.nextMilestone ? Translation.tr("Next: %1 (%2) · %3 to turn in").arg(root.tracker.nextMilestone.target).arg(root.tracker.nextMilestone.reward).arg(root.tracker.nextMilestone.remaining)
                    : Translation.tr("All 60 turned in")
            }
            RowLayout {
                spacing: 4
                ToolbarTextField {
                    id: search
                    Layout.fillWidth: true
                    Layout.fillHeight: false // ToolbarTextField fills its row's height by default
                    Layout.preferredHeight: 36
                    placeholderText: Translation.tr("Search name, area, lure or hint")
                    onTextChanged: root.query = text.trim()
                }
                IconToolbarButton {
                    visible: search.text.length > 0
                    Layout.fillHeight: false
                    implicitHeight: 36
                    text: "close"
                    onClicked: search.text = ""
                }
            }

            SecondaryTabBar {
                id: tabBar
                currentIndex: Persistent.states.overlay.silksong.tabIndex
                onCurrentIndexChanged: Persistent.states.overlay.silksong.tabIndex = tabBar.currentIndex

                SecondaryTabButton {
                    buttonIcon: "phishing"
                    buttonText: tabBar.width / 3 >= 120 ? Translation.tr("Missing (%1)").arg(root.tracker?.missingCount ?? 0) : ""
                }
                SecondaryTabButton {
                    buttonIcon: "check_circle"
                    buttonText: tabBar.width / 3 >= 120 ? Translation.tr("Collected (%1)").arg(root.tracker?.collectedCount ?? 0) : ""
                }
                SecondaryTabButton {
                    buttonIcon: "map"
                    buttonText: tabBar.width / 3 >= 120 ? Translation.tr("Areas") : ""
                }
            }

            StackLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: tabBar.currentIndex

                FishPage {
                    model: root.missingModel
                    emptyText: root.query ? Translation.tr("No match") : Translation.tr("Nothing missing")
                    delegate: Component { FishRow { mode: "missing" } }
                }
                FishPage {
                    model: root.collectedModel
                    emptyText: root.query ? Translation.tr("No match") : Translation.tr("Nothing caught yet")
                    delegate: Component { FishRow { mode: "collected" } }
                }
                FishPage {
                    model: root.areasModel
                    emptyText: Translation.tr("No match")
                    delegate: Component { AreaCard {} }
                }
            }
        }
    }

    component FishPage: Item {
        id: page
        property var model: []
        property string emptyText
        property Component delegate
        StyledListView {
            anchors.fill: parent
            clip: true
            spacing: 4
            model: page.model
            delegate: page.delegate
        }
        StyledText {
            anchors.centerIn: parent
            visible: page.model.length === 0
            text: page.emptyText
            color: Appearance.colors.colSubtext
        }
    }

    component Badge: Rectangle {
        id: badge
        property string icon
        property string label
        property bool locked: false
        implicitWidth: badgeRow.implicitWidth + 12
        implicitHeight: badgeRow.implicitHeight + 4
        radius: height / 2
        color: locked ? Appearance.colors.colErrorContainer : Appearance.colors.colTertiaryContainer
        opacity: locked ? 0.7 : 1
        RowLayout {
            id: badgeRow
            anchors.centerIn: parent
            spacing: 3
            MaterialSymbol {
                text: badge.locked ? "lock" : badge.icon
                iconSize: 14
                color: badge.locked ? Appearance.colors.colOnErrorContainer : Appearance.colors.colOnTertiaryContainer
            }
            StyledText {
                text: badge.label
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: badge.locked ? Appearance.colors.colOnErrorContainer : Appearance.colors.colOnTertiaryContainer
            }
        }
    }

    component FishRow: Rectangle {
        id: row
        required property var modelData
        property string mode: "missing"
        readonly property bool carried: modelData.status === "carried"
        readonly property bool locked: modelData.status === "missing" && !modelData.catchableNow
        width: ListView.view?.width ?? 0
        implicitHeight: rowLayout.implicitHeight + 12
        radius: Appearance.rounding.small
        color: Appearance.colors.colLayer3
        opacity: locked ? 0.55 : 1 // needs a lure you don't have yet

        RowLayout {
            id: rowLayout
            anchors {
                fill: parent
                margins: 6
                leftMargin: 8
                rightMargin: 8
            }
            spacing: 8
            StyledText {
                Layout.preferredWidth: 30
                Layout.alignment: Qt.AlignTop
                text: "#" + row.modelData.num
                color: Appearance.colors.colSubtext
                font {
                    family: Appearance.font.family.numbers
                    variableAxes: Appearance.font.variableAxes.numbers
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                RowLayout {
                    spacing: 6
                    StyledText {
                        Layout.fillWidth: true
                        text: row.modelData.name
                        elide: Text.ElideRight
                    }
                    Badge {
                        visible: row.carried
                        icon: "backpack"
                        label: row.modelData.amount > 1 ? Translation.tr("In pocket ×%1").arg(row.modelData.amount) : Translation.tr("In pocket")
                    }
                    Badge {
                        visible: row.mode === "missing" && row.modelData.lure !== "Regular"
                        icon: row.modelData.lure === "Lava" ? "local_fire_department" : "water_drop"
                        label: row.modelData.lure
                        locked: row.locked
                    }
                    StyledText {
                        visible: row.mode === "missing"
                        text: row.modelData.tier
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: row.mode === "missing"
                    text: row.modelData.places.join("\n") // one spot per line: Region › Area › Sub-area (catch %)
                    wrapMode: Text.Wrap
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colOnLayer1
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: row.mode === "missing"
                    text: row.modelData.hint
                    wrapMode: Text.Wrap
                    font {
                        pixelSize: Appearance.font.pixelSize.smaller
                        italic: true
                    }
                    color: Appearance.colors.colSubtext
                }
                StyledText {
                    visible: row.mode === "collected"
                    text: row.modelData.primaryPlace
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colSubtext
                }
            }
            MaterialSymbol {
                Layout.alignment: Qt.AlignVCenter
                visible: row.mode === "collected" && !row.carried
                text: "check_circle"
                iconSize: 20
                color: Appearance.colors.colPrimary
            }
        }
    }

    component AreaCard: Rectangle {
        id: card
        required property var modelData
        readonly property bool done: modelData.caught === modelData.total
        width: ListView.view?.width ?? 0
        implicitHeight: cardColumn.implicitHeight + 16
        radius: Appearance.rounding.small
        color: Appearance.colors.colLayer3
        opacity: done ? 0.5 : 1

        ColumnLayout {
            id: cardColumn
            anchors {
                fill: parent
                margins: 8
            }
            spacing: 3
            RowLayout {
                spacing: 6
                StyledText {
                    Layout.fillWidth: true
                    text: card.modelData.place
                    elide: Text.ElideRight
                }
                StyledText {
                    text: card.modelData.caught + " / " + card.modelData.total
                    color: Appearance.colors.colSubtext
                    font {
                        family: Appearance.font.family.numbers
                        variableAxes: Appearance.font.variableAxes.numbers
                    }
                }
                MaterialSymbol {
                    visible: card.done
                    text: "check_circle"
                    iconSize: 18
                    color: Appearance.colors.colPrimary
                }
            }
            Repeater {
                model: card.modelData.missing
                delegate: RowLayout {
                    id: missingRow
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 6
                    opacity: missingRow.modelData.catchableNow ? 1 : 0.55
                    StyledText {
                        Layout.fillWidth: true
                        text: "#" + missingRow.modelData.num + "  " + missingRow.modelData.name
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.smallie
                    }
                    MaterialSymbol {
                        visible: !missingRow.modelData.catchableNow
                        text: "lock"
                        iconSize: 14
                        color: Appearance.colors.colSubtext
                    }
                    StyledText {
                        text: root.lureName(missingRow.modelData.lure)
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }
                }
            }
        }
    }
}
