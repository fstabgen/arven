import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import Quickshell.Widgets
import "ui"
import "ui/Style.js" as Style
import "js/Tiles.js" as Tiles

// Сетка плиток. Перетаскивание меняет порядок, программа на программу — группа,
// правая кнопка — меню плитки. Всё сохраняется в settings.json.
Item {
    id: root
    property var shell
    property var service
    readonly property int columns: 4
    readonly property int cell: 84
    readonly property int gap: 8
    readonly property int step: cell + gap
    readonly property var tiles: shell.settings.launcher.tiles
    readonly property var layout: Tiles.pack(tiles, columns)
    property int menuFor: -1
    property int groupOpen: -1

    implicitWidth: columns * step - gap

    readonly property var widgets: ["system", "matrix", "calendar", "server", "wifi", "bluetooth",
                                    "disk", "battery", "screenshot", "lock", "awake", "night", "profile"]
    // то, что известно без arven-server
    readonly property var extra: ({ night: shell.settings.night.mode, profile: PowerProfiles.profile })
    property var stats: ({ battery: null, temp: null })
    function has(type) { return tiles.some(tile => tile.type === type) }

    // цифры собираются, только пока «Пуск» открыт и есть кому их показать
    Process {
        running: root.service.active && ["system", "wifi", "bluetooth", "disk", "battery", "awake"].some(type => root.has(type))
        command: [root.shell.root + "/bin/arven-server", "stats"]
            .concat(["wifi", "bluetooth"].filter(type => root.has(type)))
        stdout: SplitParser { onRead: line => root.stats = JSON.parse(line) }
    }

    onTilesChanged: { menuFor = -1; groupOpen = -1 }

    function save(next) { shell.save(settings => settings.launcher.tiles = next) }
    function entryFor(id) { return DesktopEntries.heuristicLookup(id) }
    function iconFor(id) {
        const entry = entryFor(id)
        return Quickshell.iconPath(entry ? entry.icon : id, "application-x-executable")
    }

    function open(index) {
        const tile = tiles[index]
        if (tile.type === "app") service.launch(entryFor(tile.id))
        else if (tile.type === "group") groupOpen = index
        else if (tile.type === "folder") service.openFolder(tile.path)
        else if (tile.type === "wifi") Quickshell.execDetached(["nmcli", "radio", "wifi", stats.wifi_on ? "off" : "on"])
        else if (tile.type === "bluetooth") Quickshell.execDetached(["bluetoothctl", "power", stats.bt_on ? "off" : "on"])
        else if (tile.type === "night") {
            const modes = ["off", "on", "schedule"]
            shell.save(settings => settings.night.mode = modes[(modes.indexOf(settings.night.mode) + 1) % 3])
        } else if (tile.type === "profile") {
            const list = [PowerProfile.PowerSaver, PowerProfile.Balanced]
            if (PowerProfiles.hasPerformanceProfile) list.push(PowerProfile.Performance)
            PowerProfiles.profile = list[(list.indexOf(PowerProfiles.profile) + 1) % list.length]
        } else if (tile.type === "awake") {
            Quickshell.execDetached([shell.root + "/bin/arven-idle", "awake"])
            stats = Object.assign({}, stats, { awake: !stats.awake })
        } else if (tile.type === "server") {
            service.active = false
            Quickshell.execDetached([shell.root + "/bin/arven-server"])
        } else if (tile.type === "screenshot") {
            service.active = false
            service.screenshot()
        } else if (tile.type === "lock") {
            service.active = false
            Quickshell.execDetached(["sh", "-c", shell.settings.apps.lock])
        }
    }

    Flickable {
        anchors.fill: parent
        contentHeight: root.layout.rows * root.step
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        Item {
            id: board
            width: root.implicitWidth
            height: root.layout.rows * root.step

            Repeater {
                model: root.tiles
                Rectangle {
                    id: tile
                    required property var modelData
                    required property int index
                    readonly property var place: root.layout.places[index]
                    property bool dragging: false
                    width: place ? place.w * root.step - root.gap : 0
                    height: place ? place.h * root.step - root.gap : 0
                    z: dragging ? 2 : 0
                    scale: dragging ? 1.05 : 1
                    radius: 14
                    color: area.containsMouse || dragging ? Style.hover : Style.card

                    function settle() {
                        x = Qt.binding(() => place ? place.x * root.step : 0)
                        y = Qt.binding(() => place ? place.y * root.step : 0)
                    }
                    Component.onCompleted: settle()
                    Behavior on x { enabled: !tile.dragging; NumberAnimation { duration: root.service.speed; easing.type: Easing.OutCubic } }
                    Behavior on y { enabled: !tile.dragging; NumberAnimation { duration: root.service.speed; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: root.service.speed } }

                    Loader {
                        anchors.fill: parent
                        property var tileData: tile.modelData
                        sourceComponent: root.widgets.indexOf(tile.modelData.type) >= 0 ? widgetTile : ({ clock: clockTile, weather: weatherTile, app: appTile,
                                            group: groupTile, folder: folderTile })[tile.modelData.type]
                    }

                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        drag.target: pressedButtons & Qt.LeftButton ? tile : null
                        drag.threshold: 8
                        drag.onActiveChanged: if (drag.active) tile.dragging = true
                        onReleased: {
                            if (!tile.dragging) return
                            const cx = (tile.x + tile.width / 2) / root.step
                            const cy = (tile.y + tile.height / 2) / root.step
                            const next = Tiles.drop(root.tiles, tile.index, cx, cy, root.columns)
                            tile.dragging = false
                            tile.settle()
                            if (JSON.stringify(next) !== JSON.stringify(root.tiles)) root.save(next)
                        }
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) root.menuFor = tile.index
                            else root.open(tile.index)
                        }
                    }
                }
            }
        }
    }

    // меню плитки и содержимое группы
    Rectangle {
        anchors.fill: parent
        visible: root.menuFor >= 0 || root.groupOpen >= 0
        color: "#CC1E222A"
        radius: 14
        MouseArea { anchors.fill: parent; onClicked: { root.menuFor = -1; root.groupOpen = -1 } }

        Column {
            anchors.centerIn: parent
            spacing: 6
            visible: root.menuFor >= 0
            ArButton {
                text: "Убрать плитку"
                primary: true
                onClicked: root.save(Tiles.remove(root.tiles, root.menuFor))
            }
            ArButton {
                text: "Разгруппировать"
                visible: root.menuFor >= 0 && root.tiles[root.menuFor] !== undefined && root.tiles[root.menuFor].type === "group"
                onClicked: root.save(Tiles.ungroup(root.tiles, root.menuFor))
            }
        }

        Grid {
            anchors.centerIn: parent
            columns: 3
            spacing: 8
            visible: root.groupOpen >= 0
            Repeater {
                model: root.groupOpen >= 0 && root.tiles[root.groupOpen] ? root.tiles[root.groupOpen].items : []
                Rectangle {
                    id: member
                    required property string modelData
                    width: root.cell
                    height: root.cell
                    radius: 14
                    color: memberArea.containsMouse ? Style.hover : Style.card
                    IconImage { anchors.centerIn: parent; implicitSize: 40; source: root.iconFor(member.modelData) }
                    MouseArea {
                        id: memberArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.service.launch(root.entryFor(member.modelData))
                    }
                }
            }
        }
    }

    Component {
        id: widgetTile
        Widget {
            kind: tileData.type
            stats: Object.assign({}, root.stats, root.extra)
            running: root.service.active
        }
    }
    Component {
        id: clockTile
        Item {
            SystemClock { id: time; precision: SystemClock.Minutes }
            Column {
                anchors.centerIn: parent
                spacing: 2
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatTime(time.date, "HH:mm")
                    color: Style.accent
                    font.pixelSize: 44
                    font.weight: Font.DemiBold
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: time.date.toLocaleDateString(Qt.locale("ru_RU"), "dddd, d MMMM")
                    color: Style.muted
                    font.pixelSize: 12
                }
            }
        }
    }
    Component {
        id: weatherTile
        Column {
            readonly property var now: root.service.weather
            topPadding: 34
            spacing: 4
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: parent.now.temperature
                color: Style.text
                font.pixelSize: 40
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: parent.now.text
                color: Style.muted
                font.pixelSize: 12
                wrapMode: Text.Wrap
                leftPadding: 8
                rightPadding: 8
            }
        }
    }
    Component {
        id: appTile
        Item {
            readonly property var entry: root.entryFor(tileData.id)
            IconImage { anchors.horizontalCenter: parent.horizontalCenter; y: 14; implicitSize: 36; source: root.iconFor(tileData.id) }
            Text {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                leftPadding: 4
                rightPadding: 4
                elide: Text.ElideRight
                text: parent.entry ? parent.entry.name : tileData.id
                color: Style.text
                font.pixelSize: 11
            }
        }
    }
    Component {
        id: groupTile
        Item {
            Grid {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 12
                columns: 2
                spacing: 4
                Repeater {
                    model: tileData.items.slice(0, 4)
                    IconImage { required property string modelData; implicitSize: 20; source: root.iconFor(modelData) }
                }
            }
            Text {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                anchors.horizontalCenter: parent.horizontalCenter
                text: tileData.name
                color: Style.text
                font.pixelSize: 11
            }
        }
    }
    Component {
        id: folderTile
        Item {
            IconImage { anchors.horizontalCenter: parent.horizontalCenter; y: 14; implicitSize: 36; source: Quickshell.iconPath("folder", "application-x-executable") }
            Text {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideMiddle
                text: tileData.path === "~" ? "Домой" : tileData.path.replace(/\/+$/, "").split("/").pop()
                color: Style.text
                font.pixelSize: 11
            }
        }
    }
}
