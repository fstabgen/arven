import QtQuick
import Quickshell
import "ui"

// Меню программы по правому щелчку: новое окно, закрыть все окна и закрепление.
// Открыто не больше одного меню: за это отвечает shell.openMenu.
PopupWindow {
    id: menu
    property var shell
    property Item owner
    property var entry: null
    property var windows: []
    property string pinKey: ""
    property bool pinned: false
    property bool below: false
    property bool open: false
    signal dismissed()

    anchor.item: owner
    anchor.edges: menu.below ? Edges.Bottom : Edges.Top
    anchor.gravity: menu.below ? Edges.Bottom : Edges.Top
    visible: open
    grabFocus: true
    onVisibleChanged: if (!visible) menu.dismissed()
    implicitWidth: 244
    implicitHeight: column.implicitHeight + 24
    color: "transparent"

    readonly property var actions: [
        { kind: "new", text: "Открыть новое окно", enabled: !!menu.entry },
        { kind: "close", text: "Закрыть все окна программы", enabled: menu.windows.length > 0 },
        { kind: "pin", text: menu.pinned ? "Открепить" : "Закрепить", enabled: menu.pinKey !== "" }
    ]

    function run(kind) {
        if (kind === "new") {
            if (menu.entry) menu.entry.execute()
        } else if (kind === "close") {
            const list = Array.from(menu.windows)
            for (const window of list) window.close()
        } else if (kind === "pin" && menu.pinKey !== "") {
            const key = menu.pinKey
            menu.shell.save(s => {
                const list = (s.panel.pinned || []).slice()
                const at = list.indexOf(key)
                if (menu.pinned) {
                    if (at >= 0) list.splice(at, 1)
                } else if (at < 0) list.push(key)
                s.panel.pinned = list
            })
        }
        menu.dismissed()
    }

    Rectangle {
        anchors.fill: parent
        radius: 20
        color: Style.bg
        border.width: 1
        border.color: Style.line

        Column {
            id: column
            anchors.centerIn: parent
            width: parent.width - 16
            spacing: 2
            Repeater {
                model: menu.actions
                Rectangle {
                    id: action
                    required property var modelData
                    width: column.width
                    height: 40
                    radius: 14
                    color: area.containsMouse && action.modelData.enabled ? Style.hover : "transparent"
                    opacity: action.modelData.enabled ? 1 : 0.45
                    Text {
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 14; rightMargin: 14 }
                        text: action.modelData.text
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: Style.text
                        font.pixelSize: 14
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: action.modelData.enabled
                        cursorShape: Qt.PointingHandCursor
                        onClicked: menu.run(action.modelData.kind)
                    }
                }
            }
        }
    }
}
