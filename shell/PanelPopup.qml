import QtQuick
import Quickshell
import "ui"

// Меню модуля панели: карточка MD3 над кнопкой (или под ней, если панель сверху).
// Содержимое создаётся только пока меню открыто.
PopupWindow {
    id: popup
    property Item owner
    property bool below: false
    property bool open: false
    property Component body
    signal dismissed()

    anchor.item: owner
    anchor.edges: (below ? Edges.Bottom : Edges.Top) | Edges.Right
    anchor.gravity: (below ? Edges.Bottom : Edges.Top) | Edges.Left
    visible: open
    grabFocus: true
    onVisibleChanged: if (!visible) popup.dismissed()
    implicitWidth: 360
    implicitHeight: (loader.item ? loader.item.implicitHeight : 0) + 48
    color: "transparent"

    Rectangle {
        id: card
        anchors { fill: parent; topMargin: 8; bottomMargin: 8 }
        radius: 28
        color: Style.bg
        border.width: 1
        border.color: Style.line
        opacity: popup.open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 150 } }

        Loader {
            id: loader
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
            active: popup.open
            sourceComponent: popup.body
        }
    }
}
