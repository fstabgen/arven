import QtQuick
import QtQuick.Controls

Switch {
    id: toggle
    padding: 0
    implicitWidth: 52
    implicitHeight: 32
    indicator: Rectangle {
        implicitWidth: 52
        implicitHeight: 32
        radius: 16
        color: toggle.checked ? Style.accent : Style.field
        border.width: toggle.checked && !toggle.visualFocus ? 0 : 2
        border.color: toggle.visualFocus ? Style.text : Style.muted
        Rectangle {
            readonly property int size: toggle.pressed ? 28 : toggle.checked ? 24 : 16
            width: size
            height: size
            radius: size / 2
            x: (toggle.checked ? 36 : 16) - size / 2
            y: 16 - size / 2
            color: toggle.checked ? Style.onAccent : Style.muted
            Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
            Behavior on width { NumberAnimation { duration: 120 } }
            Behavior on height { NumberAnimation { duration: 120 } }
        }
    }
    contentItem: Item {}
}
