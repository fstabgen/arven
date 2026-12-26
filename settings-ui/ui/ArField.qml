import QtQuick
import QtQuick.Controls
import "Style.js" as Style

TextField {
    id: input
    implicitHeight: 36
    leftPadding: 12
    rightPadding: 12
    color: Style.text
    placeholderTextColor: Style.muted
    selectionColor: Style.accent
    selectedTextColor: Style.onAccent
    font.pixelSize: 14
    background: Rectangle {
        radius: 10
        color: Style.field
        border.width: 1
        border.color: input.activeFocus ? Style.accent : Style.line
    }
}
