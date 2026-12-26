import QtQuick
import QtQuick.Controls
import "Style.js" as Style

Button {
    id: button
    property bool primary: false
    property bool active: false
    implicitHeight: 36
    leftPadding: 16
    rightPadding: 16
    opacity: enabled ? 1 : 0.5
    contentItem: Text {
        text: button.text
        color: button.primary ? Style.onAccent : button.active ? Style.accent : Style.text
        font.pixelSize: 14
        font.weight: button.primary || button.active ? Font.DemiBold : Font.Normal
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
    background: Rectangle {
        radius: Style.radius
        color: button.primary ? (button.hovered ? Qt.lighter(Style.accent, 1.08) : Style.accent)
             : button.active ? Style.card
             : button.hovered ? Style.hover : "transparent"
        border.width: button.visualFocus ? 2 : 0
        border.color: Style.accent
        Behavior on color { ColorAnimation { duration: 120 } }
    }
}
