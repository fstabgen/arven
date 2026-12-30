import QtQuick
import QtQuick.Layouts
import "ui"

// Редактор плиток: каждая выглядит так же, как в «Пуске».
ColumnLayout {
    id: editor
    property var tiles: []
    signal edited(var next)
    spacing: 12

    readonly property var types: ["clock", "weather", "system", "calendar", "matrix", "server", "wifi", "bluetooth",
        "disk", "battery", "screenshot", "lock", "awake", "night", "profile"]

    function change(action) {
        const next = JSON.parse(JSON.stringify(tiles))
        action(next)
        tiles = next
        edited(next)
    }

    component Preview: Rectangle {
        id: preview
        property var tile
        // те же размеры клеток, что в Tiles.js
        readonly property int wide: ["matrix", "clock", "weather", "system", "calendar"].includes(tile.type) ? 2 : 1
        readonly property int tall: ["clock", "weather", "system", "calendar"].includes(tile.type) ? 2 : 1
        width: wide * 92 - 8
        height: tall * 92 - 8
        radius: 24
        color: Style.bg
        clip: true
        TileFace { anchors.fill: parent; tile: preview.tile; running: false; stats: ({ ram: 62, cpu: 18, temp: 45, disk: 40, battery: 80 }) }
    }

    component Small: Rectangle {
        id: small
        property alias text: caption.text
        signal clicked()
        width: 24
        height: 24
        radius: 12
        color: Style.hover
        Text { id: caption; anchors.centerIn: parent; color: Style.text; font.pixelSize: 13 }
        MouseArea { anchors.fill: parent; onClicked: small.clicked() }
    }

    Text { text: "В «Пуске»"; color: Style.muted; font.pixelSize: 13 }
    Flow {
        Layout.fillWidth: true
        Layout.preferredHeight: childrenRect.height
        spacing: 8
        Repeater {
            model: editor.tiles
            Preview {
                id: placed
                required property var modelData
                required property int index
                tile: modelData
                HoverHandler { id: hover }
                Row {
                    visible: hover.hovered
                    anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; topMargin: 4 }
                    spacing: 2
                    Small { text: "‹"; visible: placed.index > 0; onClicked: editor.change(list => list.splice(placed.index - 1, 0, list.splice(placed.index, 1)[0])) }
                    Small { text: "×"; onClicked: editor.change(list => list.splice(placed.index, 1)) }
                    Small { text: "›"; visible: placed.index < editor.tiles.length - 1; onClicked: editor.change(list => list.splice(placed.index + 1, 0, list.splice(placed.index, 1)[0])) }
                }
            }
        }
    }

    Text { text: "Добавить: щёлкни по виджету"; color: Style.muted; font.pixelSize: 13 }
    Flow {
        Layout.fillWidth: true
        Layout.preferredHeight: childrenRect.height
        spacing: 8
        Repeater {
            model: editor.types.filter(type => !editor.tiles.some(tile => tile.type === type))
            Preview {
                id: spare
                required property string modelData
                tile: ({ type: modelData })
                MouseArea { anchors.fill: parent; onClicked: editor.change(list => list.push({ type: spare.modelData })) }
            }
        }
    }
}
