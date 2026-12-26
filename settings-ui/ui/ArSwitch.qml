import QtQuick
import QtQuick.Controls
import "Style.js" as Style

Switch {
    id: toggle
    padding: 0
    implicitWidth: 46
    implicitHeight: 26
    indicator: Rectangle {
        implicitWidth: 46
        implicitHeight: 26
        radius: 13
        color: toggle.checked ? Style.accent : Style.line
        border.width: toggle.visualFocus ? 2 : 0
        border.color: Style.text
        Behavior on color { ColorAnimation { duration: 120 } }
        Rectangle {
            x: toggle.checked ? 23 : 3
            y: 3
            width: 20
            height: 20
            radius: 10
            color: toggle.checked ? Style.onAccent : Style.text
            Behavior on x { NumberAnimation { duration: 120 } }
        }
    }
    contentItem: Item {}
}
