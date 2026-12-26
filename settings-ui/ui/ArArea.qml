import QtQuick
import QtQuick.Controls
import "Style.js" as Style

TextArea {
    id: input
    implicitHeight: Math.max(72, contentHeight + topPadding + bottomPadding)
    padding: 10
    color: Style.text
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
