import QtQuick
import QtQuick.Controls
import "Style.js" as Style

// Кнопка с картинкой и подсказкой при наведении.
Button {
    id: button
    property url source
    property string hint
    implicitWidth: 36
    implicitHeight: 36
    padding: 0
    ToolTip.visible: hovered && hint !== ""
    ToolTip.delay: 500
    ToolTip.text: hint
    contentItem: Item {
        Image {
            anchors.centerIn: parent
            width: 20
            height: 20
            source: button.source
            sourceSize: Qt.size(40, 40)
        }
    }
    background: Rectangle {
        radius: Style.radius
        color: button.hovered ? Style.hover : "transparent"
        border.width: button.visualFocus ? 2 : 0
        border.color: Style.accent
    }
}
